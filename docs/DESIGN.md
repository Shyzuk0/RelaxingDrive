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

## Rádio
Stanice jsou soubory `.tres` v `resources/radio_stations/`. Každá má složku
v `assets/radio/<stanice>/`. Hudbu (.ogg) stačí nakopírovat do té složky.
Dokud tam nic není, stanice hraje jednoduchou generovanou ambient hudbu
(každá jinou náladu). Hudba musí mít licenci, která dovoluje použití ve hře
(např. CC0 nebo vlastní tvorba).

Nápady: moderátor mezi písničkami, zprávy o počasí podle času ve hře,
noční stanice, která hraje jen v noci.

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
- Jaká hudba na rádiu? Vlastní, nebo volně licencovaná?
