"""Vygeneruje všechny skladby pro rádio, kazety a gramofon.

Spuštění (z kořene repa):  python3 tools/audio_gen/build_music.py [jen_id ...]
Potřebuje: numpy, oggenc (balík vorbis-tools).
Výstup: assets/radio/<stanice>/*.ogg, assets/music/*.ogg a assets/radio/tracks.json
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
    # Lesní Lo-fi 88.1
    ("radio/lesni_lofi/01_mech_a_kapradi", "lofi", 101, 50, "dorian", 76, 130, "Mech a kapradí"),
    ("radio/lesni_lofi/02_pomaly_potok", "lofi", 102, 53, "major", 72, 125, "Pomalý potok"),
    ("radio/lesni_lofi/03_sisky_na_palubce", "lofi", 103, 48, "minor", 80, 120, "Šišky na palubce"),
    ("radio/lesni_lofi/04_mlha_mezi_smrky", "lofi", 104, 55, "dorian", 70, 135, "Mlha mezi smrky"),
    ("radio/lesni_lofi/05_odpoledni_slunce", "lofi", 105, 51, "major", 84, 115, "Odpolední slunce"),
    ("radio/lesni_lofi/06_lesni_cesta", "lofi", 106, 46, "dorian", 74, 130, "Lesní cesta"),
    ("radio/lesni_lofi/07_hajovna", "lofi", 107, 52, "minor", 78, 125, "Hájovna"),
    # Ranní Káva 101.7
    ("radio/ranni_kava/01_prvni_salek", "jazzcafe", 201, 55, "major", 112, 120, "První šálek"),
    ("radio/ranni_kava/02_rosa_na_trave", "jazzcafe", 202, 57, "major", 104, 125, "Rosa na trávě"),
    ("radio/ranni_kava/03_croissant", "jazzcafe", 203, 53, "mixolydian", 118, 115, "Croissant u okna"),
    ("radio/ranni_kava/04_slunecne_rano", "jazzcafe", 204, 60, "major", 108, 120, "Slunečné ráno"),
    ("radio/ranni_kava/05_pekarna", "jazzcafe", 205, 50, "dorian", 100, 125, "Pekárna na rohu"),
    ("radio/ranni_kava/06_kolo_v_trave", "jazzcafe", 206, 58, "major", 116, 115, "Kolo v trávě"),
    # Noční Klid 92.4 (jen v noci)
    ("radio/nocni_klid/01_svetlusky", "ambient", 301, 52, "lydian", 60, 150, "Světlušky"),
    ("radio/nocni_klid/02_mesicni_jezero", "ambient", 302, 50, "major", 56, 160, "Měsíční jezero"),
    ("radio/nocni_klid/03_padajici_hvezda", "ambient", 303, 55, "lydian", 62, 140, "Padající hvězda"),
    ("radio/nocni_klid/04_tichy_les", "ambient", 304, 48, "dorian", 54, 160, "Tichý les"),
    ("radio/nocni_klid/05_spaci_udoli", "ambient", 305, 53, "major", 58, 150, "Spící údolí"),
    ("radio/nocni_klid/06_indigo", "ambient", 306, 51, "minor", 60, 150, "Indigo"),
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
    # Kazety k nalezení (id = název souboru)
    ("music/kazeta_nocni_dalnice", "synthwave", 601, 57, "minor", 92, 125, "Noční dálnice"),
    ("music/kazeta_bistro", "jazzpiano", 602, 53, "major", 120, 120, "Bistro u silnice"),
    ("music/kazeta_ukolebavka", "lullaby", 603, 60, "major", 84, 110, "Hvězdná ukolébavka"),
    ("music/kazeta_pomala_reka", "dub", 604, 50, "minor", 72, 125, "Pomalá řeka"),
    ("music/kazeta_dopis_domu", "pianosolo", 605, 55, "major", 70, 125, "Dopis domů"),
    ("music/kazeta_svetlusky_8bit", "chiplull", 606, 62, "major", 96, 100, "Světlušky v 8 bitech"),
    ("music/kazeta_cesta_k_majaku", "ballad", 607, 52, "major", 84, 120, "Cesta k majáku"),
    ("music/kazeta_destive_okno", "lofi", 608, 49, "minor", 70, 125, "Deštivé okno"),
    # Gramofonové desky (jsou v domě od začátku)
    ("music/deska_stary_salon", "jazzpiano", 701, 51, "major", 104, 120, "Starý salon"),
    ("music/deska_valcik_na_verande", "shanty", 702, 55, "major", 112, 115, "Valčík na verandě"),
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
    titles = {"res://assets/" + t[0] + ".ogg": t[7] for t in TRACKS}
    with open(os.path.join(ROOT, "assets", "radio", "tracks.json"), "w", encoding="utf-8") as f:
        json.dump(titles, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
