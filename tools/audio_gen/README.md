# Generátory zvuku

Zvuky a část hudby jsou vygenerované těmito skripty (CC0); hlavní hudba je importovaná z Open Lo-Fi (CC0).
Spouštěj z kořene repa. Potřeba: Python 3 + numpy, `oggenc` (vorbis-tools),
pro hlášky `espeak-ng` + `mbrola` + `mbrola-cz1` + `mbrola-cz2` (Linux/WSL).

| Skript | Co dělá | Doba |
|---|---|---|
| `import_openlofi.py <složka s mp3>` | skutečná lo-fi z Open Lo-Fi (CC0) do stanic, kazet a desek | ~3 min |
| `build_music.py` | vlastní skladby místních stanic (Maják, Hřeben) | ~1 min |
| `build_dj.py` | hlášky moderátorů (čte tracks.json kvůli "to byla skladba…") | ~1 min |
| `build_sfx.py` | příroda, počasí, kroky, kliky kazeťáku | ~1 min |

Jen něco: `python3 tools/audio_gen/build_music.py lesni_lofi` (filtr podle cesty).
Nová skladba = nový řádek v `TRACKS` v `build_music.py` (styl, seed, tónina, tempo, délka, název).
Styly: lofi, jazzcafe, ambient, shanty, folk, synthwave, jazzpiano, lullaby, dub,
pianosolo, chiplull, ballad (`compose.py`).
