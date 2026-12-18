"""Import skutečné lo-fi hudby z kolekce Open Lo-Fi (CC0) do rádia.

Zdroj: https://github.com/btahir/open-lofi  (licence CC0 1.0, volné použití i komerčně,
bez nutnosti uvádět autora). Stažení všech skladeb (~550 MB):
  https://github.com/btahir/open-lofi/releases/latest/download/openlofi.zip

Spuštění (z kořene repa):
  python3 tools/audio_gen/import_openlofi.py /cesta/k/rozbalenym/mp3

Co dělá: vybrané skladby převede na .ogg (32 kHz, srovnaná hlasitost) do složek stanic,
kazet a desek, doplní české názvy do assets/radio/tracks.json a seznam do
assets/radio/open_lofi_tracks.json (původní název, soubor, licence).
Potřeba: ffmpeg s libvorbis.
"""
import json
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

# cílová složka (v assets/) -> [(zdrojový soubor bez .mp3, český název)]
SELECTION = {
    "radio/lesni_lofi": [
        ("porchlight-golden-hour", "Zlatá hodinka na verandě"),
        ("window-seat-daydream", "Snění u okýnka"),
        ("soft-gold-sky", "Měkké zlaté nebe"),
        ("sunset-offbeat", "Západ slunce mimo takt"),
        ("dust-on-the-morning-keys", "Prach na ranních klávesách"),
        ("dusk-between-stoops", "Soumrak mezi schody"),
        ("glow-on-the-overpass", "Záře nad nadjezdem"),
        ("sidewalk-slow-jam", "Pomalá chůze po chodníku"),
        ("watercolors-by-the-window", "Vodovky u okna"),
        ("dog-eared-pages", "Ohmatané stránky"),
        ("chapter-by-lamplight", "Kapitola u lampy"),
        ("dust-in-the-curtains", "Prach v záclonách"),
        ("graphite-in-the-quiet", "Tužka v tichu"),
        ("brushstrokes-and-rain", "Tahy štětcem a déšť"),
    ],
    "radio/ranni_kava": [
        ("first-coffee-thoughts", "První myšlenky u kávy"),
        ("kettle-before-work", "Konvice před prací"),
        ("pancakes-in-the-sun", "Palačinky na slunci"),
        ("morning-pages", "Ranní stránky"),
        ("exhale-the-morning", "Vydechni ráno"),
        ("butter-and-windowlight", "Máslo a světlo z okna"),
        ("breezy-afternoon-terrace", "Větrná terasa odpoledne"),
        ("linen-and-limoncello", "Len a limoncello"),
        ("dust-and-hardcovers", "Prach a knihy v plátně"),
        ("stacks-of-quiet-books", "Hromádky tichých knih"),
        ("ashes-in-the-coffee-cup", "Lógr v šálku"),
        ("rain-on-the-boulevard", "Déšť na bulváru"),
        ("sunday-light-through-lace", "Nedělní světlo krajkou"),
    ],
    "radio/nocni_klid": [
        ("warm-constellations", "Teplá souhvězdí"),
        ("moonlit-moss", "Mech v měsíčním světle"),
        ("satellite-lullaby", "Ukolébavka satelitu"),
        ("soft-weightless-hours", "Měkké beztížné hodiny"),
        ("almost-floating", "Skoro ve vzduchu"),
        ("orbiting-in-silence", "Na oběžné dráze v tichu"),
        ("deep-space-loop", "Smyčka z hlubokého vesmíru"),
        ("green-after-midnight", "Zelená po půlnoci"),
        ("glasshouse-ghosts", "Duchové ve skleníku"),
        ("aurora-on-mute", "Ztlumená polární záře"),
        ("polar-afterglow", "Polární dosvit"),
        ("underwater-dreamscape", "Sen pod hladinou"),
    ],
    # Nová stanice: noční jízda (hraje celý den)
    "radio/dalnice_fm": [
        ("warm-mile-markers", "Teplé kilometrovníky"),
        ("streetlights-in-the-rearview", "Lampy ve zpětném zrcátku"),
        ("headlights-on-the-divider", "Světla na svodidlech"),
        ("half-empty-coupe", "Poloprázdné kupé"),
        ("last-train-home", "Poslední vlak domů"),
        ("midnight-window-glow", "Půlnoční okno"),
        ("empty-street-static", "Šum prázdné ulice"),
        ("rain-off-the-neon-signs", "Déšť z neonů"),
        ("platform-after-rain", "Nástupiště po dešti"),
        ("high-rise-haze", "Opar nad věžáky"),
        ("antenna-after-midnight", "Anténa po půlnoci"),
        ("blinds-and-headlights", "Žaluzie a reflektory"),
    ],
    # Nová stanice: Čtyři roční doby (počasí a období)
    "radio/rocni_doby": [
        ("a-taste-of-spring", "Ochutnávka jara"),
        ("spring-garden-loops", "Jarní zahrada"),
        ("blossoms-on-the-pavement", "Květy na dlažbě"),
        ("petals-after-rain", "Okvětní lístky po dešti"),
        ("bloom-between-showers", "Kvetení mezi přeháňkami"),
        ("hammock-in-the-shade", "Houpací síť ve stínu"),
        ("lemonade-film-grain", "Limonáda na starém filmu"),
        ("picnic-polaroids", "Polaroidy z pikniku"),
        ("autumn-on-the-window-glass", "Podzim na okenním skle"),
        ("fallen-leaves-loop", "Spadané listí"),
        ("amber-windowpane", "Jantarová okenní tabulka"),
        ("winter-turntable", "Zimní gramofon"),
        ("snow-on-the-needle", "Sníh na jehle"),
        ("fireplace-loop", "U krbu"),
        ("sidewalk-puddles", "Louže na chodníku"),
        ("mist-over-green-fields", "Mlha nad zelenými poli"),
    ],
    # Nová stanice: Retro Funk
    "radio/retro_funk": [
        ("basement-groove-86", "Sklepní groove 86"),
        ("burnt-sunset-groove", "Spálený západ slunce"),
        ("dusty-jukebox-heart", "Zaprášené srdce jukeboxu"),
        ("grandmas-kitchen-on-sunday", "Babiččina kuchyně v neděli"),
        ("mirrorball-slow-roll", "Pomalu pod diskokoulí"),
        ("motel-soul-radio", "Motelové rádio"),
        ("neon-on-the-diner-floor", "Neon na podlaze bistra"),
        ("peach-cobbler-static", "Broskvový koláč a šum"),
        ("roller-rink-reverie", "Snění na kolečkových bruslích"),
        ("summer-curbside-glow", "Letní záře u obrubníku"),
    ],
    # Nová stanice: Zen vlna
    "radio/zen_vlna": [
        ("temple-at-dawn", "Chrám za úsvitu"),
        ("bells-before-sunrise", "Zvonky před svítáním"),
        ("teacup-morning-fog", "Šálek čaje v ranní mlze"),
        ("moon-through-bamboo", "Měsíc skrz bambus"),
        ("paper-lantern-rain", "Déšť na papírových lampionech"),
        ("lanterns-in-slow-motion", "Lampiony ve zpomaleném záběru"),
        ("bamboo-shadow-waltz", "Valčík bambusových stínů"),
        ("misty-steam-quiet-dreams", "Pára a tiché sny"),
    ],
    "radio/radio_majak": [
        ("harbor-before-words", "Přístav, než padne slovo"),
        ("tide-pools-at-twilight", "Tůňky za soumraku"),
        ("sea-glass-evening", "Večer z mořského skla"),
        ("tide-stained-polaroids", "Polaroidy od přílivu"),
    ],
    "radio/horske_radio": [
        ("first-light-on-the-ridge", "První světlo na hřebeni"),
        ("misty-mountain-sunrise", "Mlhavý východ slunce v horách"),
        ("ghosts-on-the-hillside", "Duchové na stráni"),
        ("fieldnotes-at-dawn", "Zápisky za úsvitu"),
    ],
}

# Kazety k nalezení a desky do gramofonu (soubor = id ve sbírce)
COLLECTION = [
    ("music/kazeta_cafe_da_tarde", "cafe-da-tarde", "Odpolední kafíčko"),
    ("music/kazeta_vhs_heartbeat", "vhs-heartbeat", "Srdce na VHS"),
    ("music/kazeta_pastelove_noci", "cassette-pastel-nights", "Pastelové noci"),
    ("music/kazeta_rude_duny", "dusk-on-red-earth", "Soumrak na rudé zemi"),
    ("music/kazeta_savana", "savanna-slow-glow", "Pomalá záře savany"),
    ("music/kazeta_titulky", "quiet-credits", "Tiché závěrečné titulky"),
    ("music/kazeta_mango", "midnight-steam-and-mango-skin", "Půlnoční pára a mango"),
    ("music/kazeta_posledni_scena", "end-scene-glow", "Záře poslední scény"),
    ("music/kazeta_sklep", "cassette-basement-bounce", "Kazeta ze sklepa"),
    ("music/kazeta_saxofon_v_desti", "saxophone-in-the-rain", "Saxofon v dešti"),
    ("music/kazeta_ulozeni_hry", "pixel-quest-save-point", "Uložení hry"),
    ("music/kazeta_hvezdy_v_pisku", "starlight-in-the-sand", "Hvězdy v písku"),
    ("music/deska_prach_na_jehle", "dust-on-the-needle", "Prach na jehle"),
    ("music/deska_svickova_hodina", "candlelit-at-70-bpm", "Hodina při svíčkách"),
    ("music/deska_jantarovy_pokoj", "midnight-amber-room", "Jantarový pokoj o půlnoci"),
]


def convert(src_dir, src, dst):
    out = os.path.join(ROOT, "assets", dst + ".ogg")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    subprocess.run([
        "ffmpeg", "-loglevel", "error", "-y", "-i", os.path.join(src_dir, src + ".mp3"),
        "-af", "loudnorm=I=-17:TP=-1.5:LRA=11", "-ar", "32000", "-ac", "2",
        "-c:a", "libvorbis", "-b:a", "40k", out,
    ], check=True)
    return out


def main():
    src_dir = sys.argv[1]
    jobs = []
    for folder, items in SELECTION.items():
        for src, title in items:
            jobs.append((src, f"{folder}/ol_{src.replace('-', '_')}", title))
    for dst, src, title in COLLECTION:
        jobs.append((src, dst, title))
    with ThreadPoolExecutor(max_workers=os.cpu_count() or 2) as ex:
        list(ex.map(lambda j: convert(src_dir, j[0], j[1]), jobs))

    tj = os.path.join(ROOT, "assets", "radio", "tracks.json")
    titles = json.load(open(tj, encoding="utf-8")) if os.path.exists(tj) else {}
    credits = []
    for src, dst, title in jobs:
        titles["res://assets/" + dst + ".ogg"] = title
        credits.append({"file": "assets/" + dst + ".ogg", "title_cs": title,
                        "original_file": src + ".mp3", "source": "Open Lo-Fi",
                        "license": "CC0-1.0"})
    with open(tj, "w", encoding="utf-8") as f:
        json.dump(titles, f, ensure_ascii=False, indent=1)
    with open(os.path.join(ROOT, "assets", "radio", "open_lofi_tracks.json"), "w", encoding="utf-8") as f:
        json.dump(credits, f, ensure_ascii=False, indent=1)
    print(f"Hotovo: {len(jobs)} skladeb")


if __name__ == "__main__":
    main()
