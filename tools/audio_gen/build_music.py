"""Vygeneruje všechny skladby pro rádio, kazety a gramofon.

Spuštění (z kořene repa):  python3 tools/audio_gen/build_music.py [jen_id ...]
Potřebuje: numpy, oggenc (balík vorbis-tools).
Výstup: assets/radio/<stanice>/*.ogg a doplní assets/radio/tracks.json.
Hlavní stanice, kazety a desky teď hrají skutečnou hudbu (import_openlofi.py),
tady zůstaly jen vlastní skladby místních stanic (Maják, Hřeben).
"""
import json
import os
import sys
from concurrent.futures import ProcessPoolExecutor

sys.path.insert(0, os.path.dirname(__file__))
import compose  # noqa: E402
import dsp  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

# (cesta bez přípony, styl, seed, tónina (MIDI), mód, tempo, délka v s, název)
TRACKS = [
    # Rádio Maják 96.8 (místní, u vody)
    ("radio/radio_majak/01_vlny_u_mola", "shanty", 401, 50, "major", 132, 110, "Vlny u mola"),
    ("radio/radio_majak/02_rybarska_vesnicka", "shanty", 402, 55, "major", 120, 115, "Rybářská vesnička"),
    ("radio/radio_majak/03_majak_za_soumraku", "shanty", 403, 52, "minor", 108, 120, "Maják za soumraku"),
    ("radio/radio_majak/04_sit_a_lano", "shanty", 404, 57, "mixolydian", 138, 105, "Síť a lano"),
    ("radio/radio_majak/05_racci", "folk", 405, 53, "major", 100, 115, "Racci"),
    # Horské rádio Hřeben 104.3 (místní, v kopcích)
    ("radio/horske_radio/01_serpentiny", "folk", 501, 55, "mixolydian", 96, 120, "Serpentiny"),
    ("radio/horske_radio/02_chata_na_vrcholu", "folk", 502, 50, "major", 88, 125, "Chata na vrcholu"),
    ("radio/horske_radio/03_vyhlidka", "folk", 503, 57, "dorian", 92, 120, "Vyhlídka"),
    ("radio/horske_radio/04_kamenny_most", "folk", 504, 52, "major", 100, 115, "Kamenný most"),
    ("radio/horske_radio/05_horsky_vitr", "folk", 505, 48, "minor", 84, 125, "Horský vítr"),
]


def build(entry):
    path, style, seed, key, mode, bpm, secs, title = entry
    beats = compose.STYLE[style].get("beats", 4)
    bars = max(16, int(round(secs * bpm / 60.0 / beats)))
    x = compose.compose(style, seed, key, mode, bpm, bars=bars, title=title)
    q = 0 if style in ("ambient", "lullaby", "pianosolo") else -1
    dsp.write_ogg(os.path.join(ROOT, "assets", path + ".ogg"), x, quality=q)
    return path, round(len(x) / dsp.SR, 1)


def main():
    only = set(sys.argv[1:])
    todo = [t for t in TRACKS if not only or any(o in t[0] for o in only)]
    with ProcessPoolExecutor(max_workers=os.cpu_count() or 2) as ex:
        for path, secs in ex.map(build, todo):
            print(f"{path}.ogg  {secs} s", flush=True)
    tj = os.path.join(ROOT, "assets", "radio", "tracks.json")
    titles = json.load(open(tj, encoding="utf-8")) if os.path.exists(tj) else {}
    titles.update({"res://assets/" + t[0] + ".ogg": t[7] for t in TRACKS})
    with open(os.path.join(ROOT, "assets", "radio", "tracks.json"), "w", encoding="utf-8") as f:
        json.dump(titles, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
