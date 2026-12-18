"""Hlášky moderátorů pro rádio (čeština, syntéza řeči espeak-ng + MBROLA).

Spuštění (z kořene repa):  python3 tools/audio_gen/build_dj.py
Potřebuje: espeak-ng, mbrola, mbrola-cz1, mbrola-cz2, oggenc.
  (Ubuntu/Debian: sudo apt install espeak-ng mbrola mbrola-cz1 mbrola-cz2 vorbis-tools)

Výstup: assets/radio/<stanice>/dj/<kategorie>_<n>.ogg
Kategorie, které rádio používá:
  ident        – znělka / představení stanice
  time_<doba>  – morning, noon, afternoon, evening, night
  weather_<s>  – clear, fog, rain, storm, snow, after_rain
  season_<o>   – spring, summer, autumn, winter
  hour_<HH>    – hlášení času (00–23)
  back_<id>    – "to byla skladba …" (id = název souboru skladby bez .ogg)

Hlas je syntetický placeholder. Až budeš chtít, nahraj vlastní hlášky
se stejnými názvy souborů a jen je přepiš.
"""
import json
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import dsp  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

HOURS = ["půlnoc", "jedna hodina", "dvě hodiny", "tři hodiny", "čtyři hodiny", "pět hodin",
         "šest hodin", "sedm hodin", "osm hodin", "devět hodin", "deset hodin", "jedenáct hodin",
         "poledne", "třináct hodin", "čtrnáct hodin", "patnáct hodin", "šestnáct hodin",
         "sedmnáct hodin", "osmnáct hodin", "devatenáct hodin", "dvacet hodin",
         "dvacet jedna hodin", "dvacet dvě hodiny", "dvacet tři hodiny"]


def hour_line(h, station):
    w = HOURS[h]
    if h == 0:
        return f"Na {station} právě odbila půlnoc."
    if h == 12:
        return f"Je poledne. Posloucháte {station}."
    verb = "je" if w.startswith("jedna") else "jsou" if w.endswith("hodiny") else "je"
    return f"Právě {verb} {w}. Posloucháte {station}."


STATIONS = {
    "lesni_lofi": dict(
        name="Lesní lofi", voice="mb-cz1", speed=140, pitch=48,
        ident=["Lesní lofi. Hudba, která šumí jako les.",
               "Posloucháte Lesní lofi, osmdesát osm celá jedna.",
               "Tady Lesní lofi. Pohodlně se usaďte a jeďte, kam vás cesta zavede."],
        time=dict(
            morning=["Dobré ráno. V lese se probouzejí ptáci, tak ať se probudíte i vy.",
                     "Krásné ráno přeje Lesní lofi. Kafe do ruky a pomalu na cestu."],
            noon=["Je kolem poledne. Ideální čas zastavit na kraji lesa a chvíli jen tak sedět."],
            afternoon=["Odpoledne plyne pomalu. My taky nikam nespěcháme.",
                       "Hezké odpoledne. Stíny stromů se natahují přes silnici."],
            evening=["Dobrý večer. Slunce zapadá za stromy, rozsviťte si světla.",
                     "Večer v lese voní pryskyřicí. Užijte si cestu domů."],
            night=["Je noc a les spí. Jen my tu hrajeme potichu pro vás.",
                   "Dobrou noc všem, kdo ještě jedou. Pozor na srnky u silnice."]),
        weather=dict(
            clear=["Venku je jasno, výhled sahá daleko. Krásný den na projížďku."],
            fog=["Lesem se valí mlha. Jeďte pomalu a nechte se překvapit, co se z ní vynoří."],
            rain=["Prší. Kapky bubnují na střechu a my k tomu pouštíme další písničku.",
                  "Venku je mokro, uvnitř útulno. Stěrače do rytmu."],
            storm=["Někde v dálce hřmí. Bouřka je daleko, tak si klidně užijte to divadlo na obzoru."],
            snow=["Sněží. Les je bílý a tichý. Jeďte opatrně."],
            after_rain=["Po dešti voní les nejvíc. Možná uvidíte duhu."]),
        season=dict(
            spring=["Jaro je tady. Na stromech pučí listí a ptáci zpívají o sto šest."],
            summer=["Léto v plném proudu. Otevřete okýnko a pusťte dovnitř cvrčky."],
            autumn=["Podzim barví les do oranžova. Listí padá na silnici jako konfety."],
            winter=["Zima. Les zapadal sněhem a každá cesta je trochu pohádka."]),
    ),
    "ranni_kava": dict(
        name="Ranní káva", voice="mb-cz2", speed=158, pitch=55,
        ident=["Ranní káva, sto jedna celá sedm. Dobrá nálada ke každému šálku.",
               "Posloucháte Ranní kávu. Hudba, která voní čerstvým pečivem.",
               "Ranní káva. Usmějte se, den je ještě dlouhý."],
        time=dict(
            morning=["Dobré ráno! Tady Ranní káva a my vám přejeme krásný začátek dne.",
                     "Vstávat, vstávat! Teda, jen pokud chcete. Tady nikdo nespěchá."],
            noon=["Poledne! Čas na oběd, nebo aspoň na druhé kafe."],
            afternoon=["Krásné odpoledne. Co si takhle zajet pro koláč do vesnice?",
                       "Odpolední pohoda na Ranní kávě. Ano, kávu pijeme i odpoledne."],
            evening=["Dobrý večer. I Ranní káva umí být večerní. Bez kofeinu, slibujeme."],
            night=["Je noc a vy posloucháte Ranní kávu? Tak to jste opravdoví noční ptáci."]),
        weather=dict(
            clear=["Hlásíme jasno a sluníčko. Sluneční brýle s sebou!"],
            fog=["Ranní mlha jako mléko v kafi. Jeďte pomalu, rozplyne se."],
            rain=["Prší, ale to nevadí. Déšť a kafe, lepší kombinace neexistuje."],
            storm=["Na obzoru se blýská. Nebojte, bouřka je daleko a my hrajeme dál."],
            snow=["Sněží! Horká káva a sněhové vločky, co víc si přát."],
            after_rain=["Přestalo pršet. Silnice se lesknou a vzduch je jako vyměněný."]),
        season=dict(
            spring=["Jaro! Kvetou stromy a my máme chuť na jahody."],
            summer=["Léto. Ledová káva a stažená okýnka."],
            autumn=["Podzim. Dýňové latté a padající listí."],
            winter=["Zima. Svařák? Ne, za volantem raději kakao."]),
    ),
    "nocni_klid": dict(
        name="Noční klid", voice="mb-cz1", speed=118, pitch=38,
        ident=["Noční klid. Vysíláme od soumraku do svítání.",
               "Posloucháte Noční klid, devadesát dva celá čtyři. Hudba pro hvězdy.",
               "Noční klid. Ztlumte světla a poslouchejte."],
        time=dict(
            evening=["Slunce zapadlo a Noční klid se probouzí. Vítejte.",
                     "Dobrý večer. Na obloze se objevují první hvězdy."],
            night=["Je hluboká noc. Podívejte se nahoru, možná uvidíte padající hvězdu.",
                   "Noc je dlouhá a cesta tichá. Jsme tu s vámi.",
                   "Světlušky tančí nad loukou. A my hrajeme dál."],
            morning=["Obloha na východě bledne. Noční klid se brzy rozloučí. Dobré ráno."]),
        weather=dict(
            clear=["Jasná noc plná hvězd. Měsíc vám posvítí na cestu."],
            fog=["Noční mlha. Svět se zmenšil jen na kužel vašich světel."],
            rain=["Noční déšť. Šumění kapek je ta nejlepší ukolébavka."],
            storm=["Daleko na obzoru se blýská. Krásná a bezpečná podívaná."],
            snow=["Sníh v noci tiše padá a všechno utichá."],
            after_rain=["Po dešti se jezero leskne v měsíčním světle."]),
        season=dict(
            spring=["Jarní noc. Někde u vody kvákají žáby."],
            summer=["Letní noc, teplá a plná cvrčků."],
            autumn=["Podzimní noc. Vzduch je chladný a hvězdy jasnější."],
            winter=["Zimní noc. Sníh září i bez měsíce."]),
    ),
    "radio_majak": dict(
        name="Rádio Maják", voice="mb-cz2", speed=145, pitch=42,
        ident=["Rádio Maják, devadesát šest celá osm. Hlas od vody.",
               "Tady Rádio Maják. Vítejte u nás na pobřeží.",
               "Rádio Maják. Chytíte nás jen tam, kde je cítit voda."],
        time=dict(
            morning=["Dobré ráno, rybáři už jsou na vodě. A vy?"],
            noon=["Poledne u vody. Racci se perou o zbytky oběda."],
            afternoon=["Odpoledne na pobřeží. Vítr nese vůni soli."],
            evening=["Dobrý večer. Maják se právě rozsvítil."],
            night=["Noc na pobřeží. Jen šumění vln a světlo majáku."]),
        weather=dict(
            clear=["Předpověď pro námořníky. Vítr slabý, moře klidné, viditelnost výborná."],
            fog=["Předpověď pro námořníky. Hustá mlha, viditelnost malá. Maják svítí."],
            rain=["Předpověď pro námořníky. Déšť, vítr mírný, vlny do půl metru."],
            storm=["Předpověď pro námořníky. Bouřka na obzoru. Lodě zůstávají v přístavu."],
            snow=["Předpověď pro námořníky. Sněžení, mráz, led u mola."],
            after_rain=["Předpověď pro námořníky. Vyjasňuje se, vítr slábne."]),
        season=dict(
            spring=["Jaro na pobřeží. Lodě se natírají na novou sezónu."],
            summer=["Léto. Pláže jsou teplé a voda konečně taky."],
            autumn=["Podzim. Moře je šedivější, ale o to krásnější."],
            winter=["Zima na pobřeží. Prázdné pláže a ticho."]),
    ),
    "horske_radio": dict(
        name="Horské rádio Hřeben", voice="mb-cz2", speed=135, pitch=60,
        ident=["Horské rádio Hřeben, sto čtyři celá tři. Čím výš, tím líp nás slyšíte.",
               "Tady Hřeben. Pokud nás slyšíte čistě, jste někde nahoře.",
               "Horské rádio Hřeben. Hudba z kopců."],
        time=dict(
            morning=["Dobré ráno z hor. Údolí je ještě v mlze, vrcholy už na slunci."],
            noon=["Poledne na hřebeni. Ideální čas na svačinu s výhledem."],
            afternoon=["Hezké odpoledne. Serpentiny čekají."],
            evening=["Dobrý večer. Západ slunce z vyhlídky je tu nejkrásnější."],
            night=["Noc v horách. Hvězd je tu víc než kdekoli jinde."]),
        weather=dict(
            clear=["Na hřebeni je jasno. Je vidět až na druhý konec kraje."],
            fog=["Hory jsou v mlze. Jeďte opatrně, zatáčky se vynořují na poslední chvíli."],
            rain=["V horách prší. Silnice klouže, tak zvolna."],
            storm=["Nad vzdálenými kopci se blýská. My jsme v bezpečí, jen se díváme."],
            snow=["Na horách sněží. Řetězy nepotřebujete, ale pomalá jízda se hodí."],
            after_rain=["Po dešti se z údolí zvedají cáry mlhy. Nádhera."]),
        season=dict(
            spring=["Jaro v horách. Taje sníh a potoky jsou plné."],
            summer=["Léto na horách. Louky kvetou až k vrcholu."],
            autumn=["Podzim. Kopce hrají všemi barvami."],
            winter=["Zima. Hory jsou bílé a vzduch křupe."]),
    ),
}


# --- Rozšíření: nové stanice, víc hlášek, hlášky "pro radost" --------------------

STATIONS.update({
    "dalnice_fm": dict(
        name="Dálnice FM", voice="mb-cz2", speed=142, pitch=40,
        ident=["Dálnice FM, devadesát čtyři celá šest. Hudba pro dlouhé cesty.",
               "Posloucháte Dálnici FM. Kilometry ubíhají a my hrajeme.",
               "Dálnice FM. Nohu z plynu, hlavu do oblak."],
        time=dict(
            morning=["Dobré ráno řidičům. Silnice je prázdná a celá vaše."],
            noon=["Poledne na Dálnici FM. Nezapomeňte se občas protáhnout."],
            afternoon=["Odpolední jízda s Dálnicí FM. Slunce svítí do zpětného zrcátka."],
            evening=["Dobrý večer. Rozsviťte světla, začíná ta nejhezčí část jízdy."],
            night=["Noční směna na Dálnici FM. Jen vy, silnice a hudba.",
                   "Je noc a lampy ubíhají jedna za druhou. Jeďte s námi."]),
        weather=dict(
            clear=["Výhled jasný, silnice suchá. Ideální podmínky."],
            fog=["V mlze držte odstup a světla. Hudba vás povede."],
            rain=["Prší. Stěrače, pomalá jízda a dobrá písnička."],
            storm=["Na obzoru se blýská, ale my zůstáváme v klidu."],
            snow=["Sníh na silnici, takže zvolna. Nikam nespěcháme."],
            after_rain=["Po dešti se silnice leskne jako zrcadlo."]),
        season=dict(
            spring=["Jaro na silnici. Okýnko dolů a vůně kvetoucích stromů."],
            summer=["Letní jízda. Dlouhé večery a teplý vzduch."],
            autumn=["Podzimní jízda. Listí víří za autem."],
            winter=["Zimní jízda. Topení naplno a hudba nahlas."]),
    ),
    "rocni_doby": dict(
        name="Čtyři roční doby", voice="mb-cz1", speed=138, pitch=52,
        ident=["Čtyři roční doby, devadesát celá dva. Hrajeme to, co je zrovna za oknem.",
               "Posloucháte Čtyři roční doby. Hudba podle počasí.",
               "Čtyři roční doby. Každý den jiná písnička, každé období jiná nálada."],
        time=dict(
            morning=["Dobré ráno. Podívejte se z okna a my vám k tomu zahrajeme."],
            noon=["Poledne. Slunce je nejvýš a my hrajeme dál."],
            afternoon=["Krásné odpoledne ze studia Čtyři roční doby."],
            evening=["Dobrý večer. Den se loučí a my s ním."],
            night=["Dobrou noc. I v noci má každé období svou písničku."]),
        weather=dict(
            clear=["Jasno. Pouštíme něco slunečného."],
            fog=["Mlha. Hrajeme něco zasněného."],
            rain=["Prší, takže pouštíme písničky o dešti."],
            storm=["Bouřka v dálce. Zesilte si to a pozorujte blesky."],
            snow=["Sněží. Ideální chvíle na zimní písničky."],
            after_rain=["Po dešti. Hledejte duhu."]),
        season=dict(
            spring=["Je jaro, a tak hrajeme jarní písničky plné květů.",
                    "Jaro. Všechno kvete, i naše playlisty."],
            summer=["Léto. Houpací síť, limonáda a pomalé písničky.",
                    "Letní program Čtyř ročních dob je tady."],
            autumn=["Podzim. Hrajeme o spadaném listí a jantarových oknech.",
                    "Podzimní nálada na Čtyřech ročních dobách."],
            winter=["Zima. Krb, sníh a gramofon. Takový je náš zimní program.",
                    "Venku mrzne, u nás je teplo."]),
    ),
    "retro_funk": dict(
        name="Retro Funk", voice="mb-cz2", speed=160, pitch=58,
        ident=["Retro Funk, devadesát devět celá tři! Groove, který nestárne.",
               "Posloucháte Retro Funk. Kolečkové brusle nejsou povinné.",
               "Retro Funk. Zaprášené desky, čerstvá nálada."],
        time=dict(
            morning=["Dobré ráno! Na Retro Funku se vstává do rytmu."],
            noon=["Poledne! Čas na pořádný groove."],
            afternoon=["Odpolední párty na Retro Funku. Jen klidná, slibujeme."],
            evening=["Dobrý večer! Diskokoule se točí."],
            night=["Noční funk. Pomalý, měkký a hřejivý."]),
        weather=dict(
            clear=["Slunce svítí, funk hraje. Co víc chtít."],
            fog=["Mlha? Retro Funk vás prosvítí."],
            rain=["Prší, ale groove je suchý."],
            storm=["Hromy v dálce do rytmu basy."],
            snow=["Sněží. I sněhuláci tancují."],
            after_rain=["Po dešti se tančí v loužích."]),
        season=dict(
            spring=["Jarní funk, svěží jako první tráva."],
            summer=["Letní funk u obrubníku."],
            autumn=["Podzimní funk v teplé bundě."],
            winter=["Zimní funk u jukeboxu."]),
    ),
    "zen_vlna": dict(
        name="Zen vlna", voice="mb-cz1", speed=112, pitch=40,
        ident=["Zen vlna, sto šest celá pět. Nadechněte se.",
               "Posloucháte Zen vlnu. Pomalu a s klidem.",
               "Zen vlna. Čaj, mlha a tichá hudba."],
        time=dict(
            morning=["Dobré ráno. Nadechněte se s prvním světlem."],
            noon=["Poledne. Krátké zastavení, jeden nádech, jeden výdech."],
            afternoon=["Odpoledne plyne jako potok. Nechte ho téct."],
            evening=["Večer. Lampiony se rozsvěcují."],
            night=["Noc. Měsíc svítí skrz bambus."]),
        weather=dict(
            clear=["Jasné nebe, jasná mysl."],
            fog=["Mlha zahaluje svět. Není kam spěchat."],
            rain=["Déšť na papírových lampionech. Poslouchejte kapky."],
            storm=["Daleko hřmí. Tady je klid."],
            snow=["Sníh tiše padá. Všechno zpomaluje."],
            after_rain=["Po dešti voní země. Nadechněte se."]),
        season=dict(
            spring=["Jaro. Kvetou třešně."],
            summer=["Léto. Stín a šálek studeného čaje."],
            autumn=["Podzim. Listí padá bez spěchu."],
            winter=["Zima. Ticho sněhu."]),
    ),
})

# Další hlášky pro původní stanice (víc rozmanitosti).
MORE = {
    "lesni_lofi": dict(
        time=dict(morning=["Ráno v lese je nejtišší. Užijte si ho."],
                  afternoon=["Odpoledne. Lesní cesta čeká na vaše kola."],
                  night=["V noci les dýchá. Světlušky vám posvítí."]),
        weather=dict(rain=["Déšť v lese zní jako tisíc malých bubínků."],
                     fog=["Mlha mezi smrky. Jako v pohádce."])),
    "ranni_kava": dict(
        time=dict(morning=["Dobré ráno! Káva je uvařená, hudba nachystaná.",
                           "Ráno je jako prázdný šálek. Naplňte ho něčím hezkým."],
                  afternoon=["Odpolední kafe? Na Ranní kávě vždycky."]),
        weather=dict(clear=["Sluníčko svítí a ptáci zpívají. Krásný den!"])),
    "nocni_klid": dict(
        time=dict(night=["Hvězdy svítí jen pro vás. Pomalu jeďte.",
                         "Je čas, kdy spí i sovy. Skoro."])),
    "radio_majak": dict(
        time=dict(evening=["Rybáři se vracejí. Maják jim svítí na cestu."])),
    "horske_radio": dict(
        time=dict(morning=["Na hřebeni je ráno chladno, ale výhled za to stojí."])),
}
for _st, _groups in MORE.items():
    for _g, _d in _groups.items():
        for _k, _lines in _d.items():
            STATIONS[_st][_g].setdefault(_k, []).extend(_lines)

# Hlášky "pro radost": dopravní servis, tipy, pozdravy posluchačů, příběhy kraje.
FUN = dict(
    traffic=[
        "Dopravní servis. Na silnicích klid, jediná kolona je kachní rodinka u jezírka.",
        "Dopravní servis. U lesa se pase srnka, tak zpomalte a zamávejte jí.",
        "Dopravní servis. Na okruhu žádné nehody, jen hezké výhledy.",
        "Dopravní servis. Traktor u pole jede pomalu, ale stejně nikam nespěcháte.",
    ],
    tip=[
        "Tip pro řidiče. Kazety najdete v malých budkách u silnice. V autě je pustíte klávesou K.",
        "Tip. Když zastavíte na vyhlídce, vystupte a chvíli se jen dívejte.",
        "Tip. Doma na gramofonu si můžete pustit všechny nalezené kazety.",
        "Tip. Nejhezčí fotky jsou za soumraku, kdy je světlo zlaté.",
        "Tip. Místní stanice chytíte jen v jejich kraji. Zkuste přeladit u vody nebo v kopcích.",
    ],
    greeting=[
        "Pozdrav posílá babička Věra ze mlýna. Prý upekla koláč a čeká na návštěvu.",
        "Pozdravy posílá pan hajný. Prosí, ať nikdo nekrmí lišky rohlíky.",
        "Tahle písnička je pro všechny, kdo právě jedou domů.",
        "Pozdrav pro řidiče malého zeleného autíčka. Ano, myslíme vás.",
        "Paní Jana z vesnice zdraví všechny, kdo jí zamávali z auta.",
    ],
    story=[
        "Říká se, že na hřebeni stojí stará rozhledna. Kdo na ni vyleze za úsvitu, uvidí až k moři.",
        "Pamětníci vyprávějí, že jezírko u domu v noci svítí, protože se v něm koupou hvězdy.",
        "Staří lidé říkají, že kdo najde všechny kazety, uslyší celé rádio kraje.",
        "Kdysi tu jezdil vlak. Koleje zarostly, ale v noci prý občas zahouká.",
    ],
)

BACK = ["To byla skladba {t}.", "Právě dohrála skladba {t}.", "Slyšeli jste {t}."]


def tts(text, voice, speed, pitch):
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        tmp = f.name
    subprocess.run(["espeak-ng", "-v", voice, "-s", str(speed), "-p", str(pitch), "-a", "70",
                    "-w", tmp, text], check=True, stderr=subprocess.DEVNULL)
    with wave.open(tmp) as w:
        sr = w.getframerate()
        x = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float32) / 32768.0
    os.remove(tmp)
    return x, sr


def radio_voice(x, sr):
    """Zvuk "z rádia": pásmová propust, jemná komprese, trocha prostoru."""
    pad = np.zeros(int(0.25 * sr), np.float32)
    x = np.concatenate([pad, x, pad, pad])
    x = dsp.fft_filter(x, low=160.0, high=5200.0, sr=sr)
    x = dsp.peak_eq(x, 2500.0, 3.0, q=1.0, sr=sr)
    x = np.tanh(x / (np.max(np.abs(x)) + 1e-9) * 2.0) / np.tanh(2.0)
    return dsp.normalize(x.astype(np.float32), 0.8)


def write(station, cat, idx, text, cfg):
    x, sr = tts(text, cfg["voice"], cfg["speed"], cfg["pitch"])
    x = radio_voice(x, sr)
    path = os.path.join(ROOT, "assets", "radio", station, "dj", f"{cat}_{idx}.ogg")
    dsp.write_ogg(path, x, sr=sr, quality=1)


def main():
    titles = {}
    tj = os.path.join(ROOT, "assets", "radio", "tracks.json")
    if os.path.exists(tj):
        with open(tj, encoding="utf-8") as f:
            titles = json.load(f)
    count = 0
    for st, cfg in STATIONS.items():
        for i, line in enumerate(cfg["ident"]):
            write(st, "ident", i, line, cfg)
            count += 1
        for group in ("time", "weather", "season"):
            for key, lines in cfg[group].items():
                for i, line in enumerate(lines):
                    write(st, f"{group}_{key}", i, line, cfg)
                    count += 1
        for cat, lines in FUN.items():
            for i, line in enumerate(lines):
                write(st, cat, i, line, cfg)
                count += 1
        for h in range(24):
            write(st, f"hour_{h:02d}", 0, hour_line(h, cfg["name"]), cfg)
            count += 1
        prefix = f"res://assets/radio/{st}/"
        for k, (path, title) in enumerate(sorted(titles.items())):
            if path.startswith(prefix):
                tid = os.path.splitext(os.path.basename(path))[0]
                write(st, f"back_{tid}", 0, BACK[k % len(BACK)].format(t=title), cfg)
                count += 1
    print(f"Hotovo: {count} hlášek")


if __name__ == "__main__":
    main()
