# Relaxing Drive – poznámky pro Claude Code

Klidná 3D řidičská hra v **Godot 4.5 (GDScript)**, renderer **Compatibility**
(OpenGL, kvůli slabší grafice na notebooku – drž efekty lehké).
Design a styl: `docs/DESIGN.md`. Uživatel píše česky – odpovídej česky,
texty ve hře česky, identifikátory v kódu anglicky, komentáře česky.

## Spuštění a kontrola
- Hra: `godot --path .` (nebo F5 v editoru). Hlavní scéna `scenes/main.tscn`.
- Po čerstvém klonu nejdřív `godot --headless --path . --import` (vytvoří `.godot/`).
- Kontrola chyb bez okna: `godot --headless --path . --quit-after 120`
  a čti chyby/varování ve výstupu (načte a spustí hlavní scénu na pár snímků).
- Poprvé otevři projekt v editoru, ať Godot vytvoří `.godot/` a `.uid` soubory
  (ty commitni, `.godot/` ne).

## Struktura
```
scenes/        .tscn – co jde ladit v editoru (hráč, auto, dům, věci, HUD, main)
scripts/
  autoload/    Settings (kvalita, hlasitost, HUD; ukládá se), GameEvents (signály),
               Controls (klávesy), Clock (čas), Radio
  audio/       ambience.gd – generované zvuky přírody (vítr, ptáci, cvrčci)
  world/       world.gd (terén, biomy, silnice, jezírko, lampy), vegetation.gd (stromy,
               keře, kameny, levandule, slunečnice, tráva, květiny – podle biomu),
               scenery.gd (okolí domu, větrný mlýn, ohrady), weather_fx.gd (částice
               počasí, barvy období, vinětace), clouds.gd, day_night_cycle.gd, fireflies.gd
  player/      hráč pěšky (první osoba)
  vehicle/     auto (VehicleBody3D), engine_sound.gd
  house/       skořápka domu (CSG v kódu) + nábytek
  interaction/ Interactable – komponenta pro všechno, co jde použít klávesou E
  interactables/ konkrétní věci (lampa, postel, rádio, kafe, dveře, dalekohled)
  ui/          HUD, pause_menu.gd (Esc)
  util/        MeshKit – placeholder tvary a sdílené materiály
shaders/       sky (obloha, hvězdy, měsíc, duha, polární záře, blesk), terrain, grass
               (tráva kolem kamery), foliage (stromy a rostliny), road, water, clouds,
               weather_particle, vignette; palette.gdshaderinc = sdílené barvy krajiny
resources/radio_stations/  .tres stanice
assets/radio/<stanice>/    sem patří hudba (.ogg)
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
- **Nová klávesa:** přidat do `BINDINGS` v `scripts/autoload/controls.gd`.
- **Nová stanice:** zkopírovat `.tres` v `resources/radio_stations/`.
- Placeholder grafika je stavěná v kódu přes `MeshKit`. Při výměně za model
  (.glb) vlož model do scény a smaž placeholder volání.
- **Výkon:** `Settings.quality` (LOW/MEDIUM/HIGH, v menu nebo `-- --low/--medium/--high`).
  Na softwarovém GPU (llvmpipe) se sama nastaví LOW. Nové drahé efekty podle ní
  vypínej a reaguj na `Settings.changed`. Velké meshe děl na kusy (terén, silnice,
  stromy už jsou) – Compatibility má limit 8 světel na objekt.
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
- **LOD**: stromy mají do `KIND_LOD` m detailní model, dál jednoduchý.

## Testování
- Rychlá kontrola chyb: `godot --headless --path . --quit-after 120`.
- Screenshot bez okna (Linux, Xvfb): spustit hru pod `xvfb-run` s
  `--rendering-driver opengl3` a skriptem, který po pár snímcích uloží
  `get_viewport().get_texture().get_image()`.
- Ověřeno: auto jede po +Z (kladný `engine_force` = dopředu).

## Známé věci k doladění
- Ladění auta (pérování, tření, síla motoru) je odhad – dolaď podle pocitu.
- Bílé stěny a cesta jsou ve dne hodně světlé; případně snížit `sun.light_energy`.
