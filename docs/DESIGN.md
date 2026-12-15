# Relaxing Drive – design a styl

> Živý dokument. Co je označené **(odhad)**, je můj návrh. Potvrď to nebo změň.

## Vize v jedné větě
Klidná 3D hra: probudíš se v útulném domku, vyjdeš ven, sedneš do auta
a jedeš krajinou. Ve dne je klid a pohoda, v noci je to jako z pohádky.
Žádný stres, žádné skóre.

## Hlavní smyčka (zatím)
1. Spawn v domě → pár věcí k prozkoumání (lampa, rádio, kafe, dalekohled, postel).
2. Ven dveřmi → auto stojí na příjezdové cestě.
3. Nasednout (E) → jet po okružní silnici, pustit si rádio.
4. Kdykoli zastavit, vystoupit (F), jít se projít, vrátit se.
5. Den plynule přejde v noc (1 den = 20 minut, **odhad**), postel umí čas posunout.

## Styl grafiky – návrh: „malované low-poly“ **(odhad)**
Stylizované 3D, žádný realismus. Důvody: vypadá hezky i s jednoduchými modely,
dobře se dělá v Godotu a dobře sedí k referenční fotce.

- **Tvary:** jednoduché, zakulacené, mírně „hračkové“ proporce. Low-poly terén
  s plochým stínováním, stromy jako kužely a koule (později vlastní modely).
- **Materiály:** jednobarevné matné plochy, žádné detailní textury. Barevnost
  řeší paleta a světlo, ne textury.
- **Světlo:** měkké, teplé. Mlha do dálky dělá hloubku a schová konec světa.
  Glow (bloom) na lampách, oknech, světluškách a měsíci.
- **Kamera:** pěšky první osoba, v autě kamera za autem (later: volitelný pohled z kabiny).
- Další krok, až bude chuť: toon/cel shader s jemným rim light (okraje objektů
  lehce prosvícené, jako na referenci).

### Den – příjemný, mírumilovný, klidný
| Prvek | Barva |
|---|---|
| Obloha nahoře | `#5d9ee6` |
| Obzor | `#cfe8f5` (ráno do broskvové `#f6dcc0`) |
| Tráva | `#78ad66` → `#a6c968` |
| Silnice | `#55586a`, krajnice `#c2b48e` |
| Stromy | jehličnany `#3f7d5c`, listnaté `#8fbf5f`, občas kvetoucí `#f2b5c8` |
| Dům | stěny `#efe3c8`, střecha `#b5533c` |

Svítání a západ: broskvová a oranžová na obzoru (`#f0a07a`, `#ff9a66`).

### Noc – pohádková (podle referenční fotky)
Co si z fotky bereme (náladu, ne konkrétní věci z té hry):
- **Obloha:** sytě indigo až fialová (`#0b1035` nahoře, `#2d2a6e` u obzoru),
  hodně hvězd, které jemně blikají, slabá mléčná dráha.
- **Měsíc:** jasný srpek s jemnou září kolem.
- **Padající hvězdy:** občas, krátce (každých ~9 s někde na obloze).
- **Světlušky:** malé teplé žlutozelené tečky, pomalu poletují.
- **Zem je čitelná:** noc není černá. Měsíční světlo je namodralé (`#9fb4ff`),
  tráva v noci působí modrozeleně. Hráč vždycky vidí, kam jde.
- **Teplá světla jako kontrast:** lampy u silnice, okna domu, lucerny
  (`#ffd59a`) proti studené modré noci. To je hlavní kouzlo té fotky.
- **Svítící voda:** jezírko kousek od domu v noci jemně modře svítí a třpytí se.
- **Květiny v noci lehce září** (bílé, žluté, růžové, levandulové, modré).
- **Lucerna u dveří** se v noci sama rozsvítí (teplé světlo jako na fotce).
- **Zaoblené stromy** s okraji lehce prosvícenými měsícem (rim light, později).

Paletu ladíš na jednom místě: `scripts/world/day_night_cycle.gd` → `keyframes`.

## Systémy v kostře
| Systém | Kde | Stav |
|---|---|---|
| Čas a den/noc | `autoload/clock.gd`, `world/day_night_cycle.gd`, `shaders/sky.gdshader` | hotovo (základ) |
| Svět: terén, silnice, stromy, lampy | `world/world.gd` | procedurální, okružní silnice ~2,4 km |
| Hráč pěšky | `player/player.gd` | chůze, sprint, skok, interakce |
| Interakce | `interaction/interactable.gd` | komponenta, snadno se přidává |
| Dům a věci | `house/`, `interactables/` | dveře, lampa, rádio, kafe, dalekohled, postel |
| Auto | `vehicle/car.gd` | VehicleBody3D, nastupování, kamera, světla |
| Rádio | `autoload/radio.gd`, `resources/radio_stations/` | 3 stanice, placeholder hudba |
| HUD | `ui/hud.gd` | nápověda, hodiny, rádio, rychlost |

## Rádio, kazety, gramofon
| Stanice | Frekvence | Co hraje |
|---|---|---|
| Lesní Lo-fi | 88.1 | chillhop, 14 skladeb |
| Čtyři roční doby | 90.2 | lo-fi o počasí a obdobích, **vybírá podle aktuálního období a počasí** |
| Noční Klid | 92.4 | ambient lo-fi, **vysílá jen od soumraku do svítání** |
| Dálnice FM | 94.6 | noční jízda, neon, lampy |
| Rádio Maják | 96.8 | **místní** – valčíky a jazz od moře, chytí se u vody |
| Retro Funk | 99.3 | pomalý funk a soul groove |
| Ranní Káva | 101.7 | jazzhop do kavárny |
| Horské rádio Hřeben | 104.3 | **místní** – folk a horský ambient, čím výš, tím čistší |
| Zen vlna | 106.5 | asijské zen lo-fi |

Hudba je skutečná lo-fi z kolekce Open Lo-Fi (CC0), viz `assets/CREDITS.md`.
Moderátor má i dopravní servis, tipy, pozdravy posluchačů a pověsti kraje.

- Stanice "vysílají pořád": přeladíš pryč a zpět a skladba mezitím běžela dál.
- **Moderátor** mezi skladbami: hlášení hodin, počasí (u Majáku předpověď pro
  námořníky), roční období, denní doba, "to byla skladba…". Hlas je syntetický
  placeholder (espeak-ng + MBROLA) – nahraď vlastní nahrávkou se stejným názvem souboru.
- **Kazety:** 12 kusů v "kazetových budkách" podél silnice. V autě **K** = další kazeta
  → … → vysunout (zpět rádio). Hrají dokola (auto-reverse), s šumem pásku.
- **Gramofon** v domě (u police): 3 desky od začátku + všechny nalezené kazety.
- **Ticho:** R vypne rádio – zůstane jen motor a příroda.

## Zvuky prostředí
- Podle biomu (`world.biome_at`): les (šumění listí, datel, potůček), louka a pole
  (cvrčci, sarančata v létě), jezero (šplouchání, žáby v noci, racek), hory (silnější vítr),
  pobřeží (příboj, racci), vesnice (pes, zvony) – pro budoucí biomy už připraveno.
- Denní doba: ranní ptačí sbor, ve dne ptáci, v noci cvrčci, sovy, žáby.
- Roční období: v zimě ticho, vrány a vítr; na podzim víc listí; v létě cvrčci a sarančata.
- Počasí: déšť (slabý/silný), na střechu domu a auta bubnuje, po dešti kapky,
  bouřka = hrom s zpožděním po blesku, ve sněhu kroky křupou.
- V zavřeném autě a v domě je příroda tlumená (filtr). Okýnko: `GameEvents.vehicle_window_changed`.
- Kroky: tráva, cesta, dřevěná podlaha, sníh. Zvony z dálky v 7, 12 a 18 hodin.

## Roadmapa (návrh)
1. **Kostra** (tohle) – vše funguje s placeholdery.
2. **Pocit z jízdy** – doladit auto, zvuk motoru, kamera myší, pohled z kabiny.
3. **Krajina** – silnice do kopců a mostů, jezero se svítící vodou, výhledy.
4. **Grafika** – vlastní modely (Blender → .glb), toon shader, lepší stromy a tráva.
5. **Dům** – víc věcí (kytara, gramofon, kočka, kniha, fotky), dekorace.
6. **Atmosféra** – počasí (mlha, déšť), zvuky přírody, ptáci ve dne, cvrčci v noci.
7. **Ukládání** – pozice, čas, stanice.

## Otevřené otázky
- Má být svět jedna velká smyčka, nebo víc cest a míst, kam dojet?
- Jaké auto? (malé retro autíčko je v kostře jako placeholder)
