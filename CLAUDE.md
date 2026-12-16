# Relaxing Drive – poznámky pro Claude Code

Klidná 3D řidičská hra v **Godot 4.5 (GDScript)**, renderer **Compatibility**
(OpenGL, kvůli slabší grafice na notebooku – drž efekty lehké).
Design a styl: `docs/DESIGN.md`. Uživatel píše česky – odpovídej česky,
texty ve hře česky, identifikátory v kódu anglicky, komentáře česky.

## Spuštění a kontrola
- Hra: `godot --path .` (nebo F5 v editoru). Spouští se `scenes/ui/loading_screen.tscn`,
  ten na pozadí načte svět `scenes/main.tscn` a nad ním se ukáže hlavní menu.
  Rovnou do hry bez menu: `godot --path . -- --play`.
- Po čerstvém klonu nejdřív `godot --headless --path . --import` (vytvoří `.godot/`).
- Kontrola chyb bez okna: `godot --headless --path . --quit-after 120`
  a čti chyby/varování ve výstupu (načte a spustí hlavní scénu na pár snímků).
- Poprvé otevři projekt v editoru, ať Godot vytvoří `.godot/` a `.uid` soubory
  (ty commitni, `.godot/` ne).

## Struktura
```
scenes/        .tscn – co jde ladit v editoru (hráč, auto, dům, věci, HUD, main)
scripts/
  autoload/    Settings (kvalita, hlasitost, HUD, zen; ukládá se), GameEvents (signály),
               Controls (klávesy + přemapování), Clock (čas), Radio (rádio, kazeťák,
               sbírka), Weather, Game (hlavní menu, ukládání hry, cesta domů, nová hra)
  audio/       ambience.gd – zvuky prostředí (biom, počasí, období, auto/dům), kroky,
               hrom, rozmístění kazet; sound_zone.gd – místo se zvukem (potok, vesnice…)
  world/       world.gd (terén, biomy, silnice, jezírko, lampy), vegetation.gd (stromy,
               keře, kameny, levandule, slunečnice, tráva, květiny – podle biomu),
               scenery.gd (okolí domu, větrný mlýn, ohrady), weather_fx.gd (částice
               počasí, barvy období, vinětace), clouds.gd, day_night_cycle.gd, fireflies.gd
  player/      hráč pěšky (první osoba)
  vehicle/     auto (VehicleBody3D) – car.gd (vstup, kamera z kabiny, světla, páka),
               drivetrain.gd (motor, spojka, manuál 1–5/6 + R), car_model.gd (vzhled
               karoserie + interiér v kódu), gear_overlay.gd (schéma H), engine_sound.gd
  house/       skořápka domu (CSG v kódu) + nábytek
  interaction/ Interactable – komponenta pro všechno, co jde použít klávesou E
  interactables/ konkrétní věci (lampa, postel, rádio, kafe, dveře, dalekohled)
  ui/          hud.gd, pause_menu.gd (Esc), main_menu.gd (menu nad živým světem),
               loading_screen.gd, settings_panel.gd + controls_panel.gd (sdílené
               panely menu), ui_style.gd (barvy, kartičky, téma tlačítek)
  util/        MeshKit – placeholder tvary a sdílené materiály
  discovery/   foťák, cestovní deník a místa k objevení – viz docs/DISCOVERY.md
shaders/       sky (obloha, hvězdy, měsíc, duha, polární záře, blesk), terrain, grass
               (tráva kolem kamery), foliage (stromy a rostliny), road, water, clouds,
               weather_particle, vignette; palette.gdshaderinc = sdílené barvy krajiny
resources/radio_stations/  .tres stanice (noční, místní: night_only, is_local, home_biomes…)
assets/radio/<stanice>/    skladby (.ogg), dj/ = hlášky moderátora, tracks.json = názvy skladeb
assets/music/              kazety (kazeta_*.ogg) a gramofonové desky (deska_*.ogg)
assets/sfx/                zvuky (*_loop.ogg = smyčky)
tools/audio_gen/           Python generátory hudby, hlášek a zvuků (viz README tam)
```

## Konvence
- Statické typy všude, kde to jde. Odsazení tabulátory.
- **Nepoužívej `class_name`.** Sdílené skripty (`MeshKit`, `Interactable`,
  `RadioStation`) se načítají přes `const Jmeno := preload("res://...")`
  na začátku skriptu, který je používá. Důvod: globální třídy fungují až po
  importu v editoru a při spuštění čerstvého klonu přes `--path` hra padala.
- Systémy spolu mluví přes signály v `GameEvents`, ne přes přímé odkazy.
- **Nová interaktivní věc:** nová scéna v `scenes/interactables/` se skriptem,
  v `_ready()` `Interactable.attach(self, "Text", velikost, offset)` a připojit
  `interacted`. Pak ji vložit do `scenes/house/house.tscn` (nebo kamkoli).
- **Cokoli, co má reagovat na noc:** `add_to_group("night_lights")` a metoda
  `set_night(night: float)` (0 = den, 1 = noc).
- **Nová klávesa:** přidat do `BINDINGS` v `scripts/autoload/controls.gd` a popisek
  do `GROUPS` (menu Ovládání). Hráč si ji pak může přemapovat (user://controls.cfg).
  V textech pro hráče nepiš klávesu natvrdo – `Controls.key_label("akce")`.
- **Ukládání hry:** `Game` ukládá do user://savegame.json čas, počasí, hráče, auta
  a rádio (sám každých 90 s, při vystoupení, spaní, F5, odchodu do menu a zavření okna).
  Nový systém se stavem: `add_to_group("saveable")` + `save_state() -> Dictionary`
  a `load_state(data)` (jen JSON typy); uzel vzniklý později si data vezme přes
  `Game.get_saved(klíč)`. Deník (Discovery) a sbírka kazet se ukládají samy.
- **Hlavní menu** = svět pozastavený (`get_tree().paused`), `Game.in_menu == true`.
  Kdo čte vstup, má se v pauze nechat být (jako dosud).
- **UI vzhled:** písmo Nunito (`resources/ui/nunito.tres`, celý projekt), barvy
  a kartičky v `scripts/ui/ui_style.gd`. HUD = průhledné kartičky v rozích.
- **Nová stanice:** zkopírovat `.tres` v `resources/radio_stations/`, skladby do
  `assets/radio/<stanice>/`, hlášky do `.../dj/` (názvy viz `tools/audio_gen/build_dj.py`).
- **Zvuky:** hudba přes sběrnici `Music`, příroda `AmbienceOutside` (tlumí se filtrem
  v zavřeném autě / v domě, posílá do `Ambience`), ostatní `Effects`.
  Hudba: Open Lo-Fi (CC0, `import_openlofi.py`), zvuky a místní stanice vygenerované
  skripty v `tools/audio_gen/`. Licence vždy zapsat do `assets/CREDITS.md`.
- **Kazeta ve světě:** `scenes/interactables/cassette.tscn` s `cassette_id` = název
  souboru v `assets/music/` bez `.ogg`. Sebrání vyšle `GameEvents.cassette_found`.
- Placeholder grafika je stavěná v kódu přes `MeshKit`. Při výměně za model
  (.glb) vlož model do scény a smaž placeholder volání.
- **Výkon:** `Settings.quality` (LOW/MEDIUM/HIGH, v menu nebo `-- --low/--medium/--high`).
  Na softwarovém GPU (llvmpipe) se sama nastaví LOW. Nové drahé efekty podle ní
  vypínej a reaguj na `Settings.changed`. Velké meshe děl na kusy (terén, silnice,
  stromy už jsou) – Compatibility má limit 8 světel na objekt.
- **Stavby z MeshKit krabic** na konci slouč: `MeshMerge.merge(koren, pohyblive_uzly)`
  (`scripts/util/mesh_merge.gd`) – jeden mesh na materiál. Uzly se skriptem a meshe
  s potomky se neslučují. Proto sdílej materiály (MeshKit.mat, CarModel._mat jsou cache);
  materiál měněný za běhu si zduplikuj (MeshKit.unique_mat).
- Hromadné věci (stromy, tráva) = MultiMesh a buffer plněný najednou.
  Pozor: Packed pole (PackedFloat32Array…) se do funkcí předávají **kopií**.
- Výšku terénu čti přes `world.height_at(x, z)` (rychlé, z mřížky).
- Tráva je "koberec" kolem kamery v `grass.gdshader`; co má být bez trávy
  (cesta, dům, voda), řeší masky v tom shaderu.
- Barvy vrcholů jsou sRGB – v shaderu `pow(COLOR.rgb, vec3(2.2))`,
  ve StandardMaterial `vertex_color_is_srgb = true`.
- V sky shaderu v Compatibility nejde `TIME` uvnitř vlastních funkcí – předej parametrem.
- Fyzikální vrstvy: 1 world, 2 player, 4 interactable (maska 8).

## Grafika, biomy, počasí
- **Biomy** (world.gd): louka u domu, les, pole, vrchovina – úseky kolem smyčky
  (`BIOME_SECTORS`). `biome_weights_at(x, z)` → Color(r les, g pole, b vrchovina,
  a louka), `biome_at(x, z)` → "meadow"/"forest"/"field"/"mountain"/"lake".
  Shadery čtou váhy z textury `make_biome_texture()`.
- **Barvy krajiny** na jednom místě: `shaders/palette.gdshaderinc` (`ground_color`).
  Terén i tráva ho používají, takže tráva má odstín terénu pod sebou.
- **Globální parametry shaderů** (Projekt > Nastavení > Shader Globals):
  `snow_cover`, `wetness`, `wind`, `autumn`, `blossom`, `leaf_tint`, `ground_tint`,
  `night_amount`. Nastavuje je `weather_fx.gd` (a `night_amount` day_night_cycle.gd).
  Nový shader na ně reaguje přes `#include "res://shaders/palette.gdshaderinc"`.
- **Počasí a období**: autoload `Weather` (jen data, plynulé `rain/snow/fog/storm/
  wetness/snow_cover`). Vizuál: weather_fx.gd, day_night_cycle.gd (paleta, mlha,
  blesk, duha, polární záře), clouds.gd. V menu jde počasí i období zamknout.
- **Stromy** = `foliage.gdshader`: UV.x 0 = dřevo, 1 = listí (barva instance),
  UV.y = stínování odspodu. Modely v `vegetation.gd` (`_make_mesh`, `_make_lod_mesh`).
  Nový druh: přidat do `Kind`, `KIND_*` tabulek a `BIOME_TREES`.
- **Stavby u silnice** (benzínka): místo spočítá `world._compute_sites()` (Transform3D, +X podél
  silnice, +Z od silnice) a přidá ho do `_flat_sites` – terén se tam srovná, stromy/lampy/tráva
  se mu vyhnou (`is_near_site`, `clear_sites()` pro grass shader, max 4). Benzínka: `gas_station.gd`.
- **Ranní mlha** (day_night_cycle.gd `_mist`, losuje se každý den v `_roll_day`): hustší
  vzdálenostní mlha + vrstvy v údolích (`valley_mist.gd`, `mist.gdshader`, jen podle výškové
  mapy – Compatibility nedává hloubkovou texturu v průhledném průchodu). Polární záře se
  losuje taky (v zimě skoro vždy), duha po dešti i při slábnoucí přeháňce.
- **Odbočka do hor** (`world._compute_branch`): ze smyčky ve vrchovině (místo, kde se smyčka
  nejvíc stáčí dovnitř) serpentiny na kopec `hill_at()` (hladký zvon HILL_RADIUS/HILL_HEIGHT).
  `branch_points` = otevřená cesta s výškou; `_road_dist` je vzdálenost od obou silnic a `_road_y`
  výška nejbližší silnice – terén u silnice ji převezme. Nahoře `lookout_tower.gd`
  (rampy jako neviditelné kolize, `lookout_site`), u odbočky ukazatel.
- **Řeka** (`world._compute_river`, `river_points`, hladina `RIVER_Y`): z hor přes smyčku
  (most `bridge.gd`, smyčka se nad řekou zvedne o `BRIDGE_HUMP`) a přes začátek odbočky
  (brod – asfalt 15 cm pod hladinou) do jezírka. Koryto vyhloubí `_height_formula` podle
  `_river_dist`; `is_in_lake()` platí i pro řeku (stromy, místa). Šum vody = sound_zone "stream".
- **Silnice** má vlastní kolizi (`_build_road_path`), terén pod ní je propadlý o `ROAD_SINK`.
- **LOD**: stromy mají do `KIND_LOD` m detailní model, dál jednoduchý.

## Testování
- Rychlá kontrola chyb: `godot --headless --path . --quit-after 120`.
- Screenshot bez okna (Linux, Xvfb): spustit hru pod `xvfb-run` s
  `--rendering-driver opengl3` a skriptem, který po pár snímcích uloží
  `get_viewport().get_texture().get_image()`.
- Ověřeno: auto jede po +Z (kladný `engine_force` = dopředu).

## Auto (manuál, první osoba)
- Řízení z kabiny (`CockpitCamera`), C přepne na kameru zvenku. Řidič sedí na +X.
- Ovládání: W plyn, mezerník/S brzda, Shift spojka, X ruční brzda (přepínač),
  LMB držet = ruka na páce (myš posouvá páku ve schématu H), L světla, V dálková,
  1/3 blinkry (samy se vypnou po zatočení), 2 výstražná, G klakson, N stěrače (vyp/pomalu/rychle).
- Volby: J = automat/manuál (jen když auto stojí; výchozí z `Settings.automatic_gearbox`, pokud existuje),
  U = tempomat (od 30 km/h, brzda/spojka ho vypne), O = okýnko (vyšle `GameEvents.vehicle_window_changed`).
  Automat: páka dopředu = D, R = zpátečka, plyn z neutrálu sám zařadí D.
- Pes (`car_dog.gd`, export `has_dog`): sedí vzadu, po sebrání deníku přeskočí na sedadlo spolujezdce; E = pohladit.
- Kapky na skle: `shaders/windshield_rain.gdshader` (parametr `drops` podle `Weather.rain`), zvuky klaksonu a blinkru `car_sounds.gd`.
- `gear_count` (5/6), `peak_torque`, `power_scale`, `body_style` jsou exporty na autě;
  v main.tscn jsou dvě auta (hatchback 5 st., kombi 6 st.).
- Bez spojky to při řazení skřípe a nezařadí. Na moc nízký převod (nad 115 % omezovače) to nepustí.
- Auto má `linear_damp = 0` (výchozí tlumení projektu brzdilo ~3 kN); odpor = `air_drag` + `rolling_resistance`. Motor chcípne při zastavení v převodu;
  znovu naskočí po sešlápnutí spojky (nebo v neutrálu).
- Provoz: `traffic.gd` (uzel Traffic v main.tscn) – auta jedou po `world.road_points` v pravém pruhu,
  bez fyziky (AnimatableBody3D), zpomalí za autem/hráčem; počet podle kvality. Hráčova auta jsou ve skupině `player_cars`.
  `CarModel.build(..., simple = true)` = lehký model bez interiéru a světel.
- Marker `PassengerSeat` = místo na sedadle spolujezdce (deník). V kabině paprsek z očí
  řidiče najde Interactable a E ho použije (jinak E = další stanice).

## Známé věci k doladění
- Ladění auta (pérování, tření, síla motoru) je odhad – dolaď podle pocitu.
- Bílé stěny a cesta jsou ve dne hodně světlé; případně snížit `sun.light_energy`.
