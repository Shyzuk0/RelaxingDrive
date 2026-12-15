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
  autoload/    Graphics (kvalita), GameEvents (signály), Controls (klávesy), Clock (čas), Radio
  world/       world.gd (terén, silnice, stromy, lampy), day_night_cycle.gd, fireflies.gd
  player/      hráč pěšky (první osoba)
  vehicle/     auto (VehicleBody3D)
  house/       skořápka domu (CSG v kódu) + nábytek
  interaction/ Interactable – komponenta pro všechno, co jde použít klávesou E
  interactables/ konkrétní věci (lampa, postel, rádio, kafe, dveře, dalekohled)
  ui/          HUD
  util/        MeshKit – placeholder tvary a sdílené materiály
shaders/       sky.gdshader (obloha, hvězdy, měsíc, padající hvězdy)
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
- **Výkon:** `Graphics.low_quality` se zapne samo na softwarovém GPU (llvmpipe)
  nebo s `-- --low`. Nové drahé efekty (stíny, glow, částice) podle něj vypínej.
  Velké meshe děl na kusy (terén i silnice už jsou) – Compatibility má limit
  8 světel na objekt.
- Fyzikální vrstvy: 1 world, 2 player, 4 interactable (maska 8).

## Známá rizika (kostra psaná bez spuštění Godotu)
Kód byl napsán a syntakticky zkontrolován (gdtoolkit), ale **nebyl spuštěn
v Godotu**. Při prvním spuštění zkontroluj hlavně:
- `car.gd`: předpoklad, že VehicleBody3D jede po +Z a kladný `steering` = doleva.
  Kdyby auto jelo obráceně, otoč znaménka v `_physics_process`.
- Ladění auta (pérování, tření, síla motoru) je odhad.
- `house.gd`: CSGPolygon3D štíty střechy – směr vytažení (`depth`).
- `world.gd`: pořadí vrcholů (líc nahoru). Kdyby byl terén/silnice tmavý
  nebo neviditelný shora, prohoď pořadí vrcholů v `_add_tri` / `_strip_mesh`.
- Výkon generování terénu (GDScript, ~40 tis. trojúhelníků) při startu.
