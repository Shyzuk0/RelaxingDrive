# Generátory zvuku

Všechno audio ve hře je vygenerované těmito skripty (hudba i zvuky = CC0).
Spouštěj z kořene repa. Potřeba: Python 3 + numpy, `oggenc` (vorbis-tools),
pro hlášky `espeak-ng` + `mbrola` + `mbrola-cz1` + `mbrola-cz2` (Linux/WSL).

| Skript | Co dělá | Doba |
|---|---|---|
| `build_music.py` | 39 skladeb: stanice, kazety, desky + `assets/radio/tracks.json` | ~3 min |
| `build_dj.py` | hlášky moderátorů (čte tracks.json kvůli "to byla skladba…") | ~1 min |
| `build_sfx.py` | příroda, počasí, kroky, kliky kazeťáku | ~1 min |

Jen něco: `python3 tools/audio_gen/build_music.py lesni_lofi` (filtr podle cesty).
Nová skladba = nový řádek v `TRACKS` v `build_music.py` (styl, seed, tónina, tempo, délka, název).
Styly: lofi, jazzcafe, ambient, shanty, folk, synthwave, jazzpiano, lullaby, dub,
pianosolo, chiplull, ballad (`compose.py`).
