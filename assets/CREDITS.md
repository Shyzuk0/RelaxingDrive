# Zvuky a hudba – původ a licence

## Skutečná lo-fi hudba – Open Lo-Fi (CC0)
Většina hudby v rádiu, všechny kazety a desky pochází z kolekce **Open Lo-Fi**
(https://github.com/btahir/open-lofi). Autor ji věnoval do volného díla pod licencí
**CC0 1.0 Universal** (plné znění: `assets/radio/OPEN_LOFI_LICENSE.txt`):
použití ve hře, úpravy i prodej jsou povolené a autora není nutné uvádět.
Autor uvádí, že skladby vytvořil v Suno v5 jako platící člen (vlastní je) a daroval je
do volného díla.

- Soubory `assets/radio/*/ol_*.ogg`, `assets/music/*.ogg`.
- Seznam s původními názvy: `assets/radio/open_lofi_tracks.json`.
- Ve hře mají skladby české názvy (`assets/radio/tracks.json`).
- Převod: `tools/audio_gen/import_openlofi.py` (ffmpeg, srovnání hlasitosti, Ogg Vorbis 40 kb/s).

## Vlastní generovaná hudba a zvuky (CC0)
Skladby místních stanic Rádio Maják a Horské rádio Hřeben (soubory bez `ol_`)
a všechny zvuky (`assets/sfx/*.ogg`) jsou vlastní tvorba vygenerovaná skripty
v `tools/audio_gen/`. Licence CC0.

## Hlas moderátora
Hlášky (`assets/radio/*/dj/*.ogg`) jsou syntetická řeč z espeak-ng s hlasy MBROLA cz1/cz2.
Hlasové databáze MBROLA dovolují volné nekomerční použití; **před případným prodejem
hry hlášky nahraď vlastní nahrávkou** (stejné názvy souborů) nebo hlasem s komerční licencí.
