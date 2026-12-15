"""Skladatel: z popisu stylu vygeneruje celou skladbu (akordy, bas, bicí, melodie).

Všechny skladby jsou vlastní tvorba vygenerovaná tímto skriptem
=> volná licence CC0, smí se použít ve hře bez omezení.
"""
import numpy as np

import dsp
import instruments as ins
from dsp import SR

SCALES = {
    "major": [0, 2, 4, 5, 7, 9, 11],
    "minor": [0, 2, 3, 5, 7, 8, 10],
    "dorian": [0, 2, 3, 5, 7, 9, 10],
    "mixolydian": [0, 2, 4, 5, 7, 9, 10],
    "lydian": [0, 2, 4, 6, 7, 9, 11],
}

# Progrese jako stupně stupnice (0 = I). Každý akord trvá 1 takt (nebo dle "bars_per_chord").
PROGRESSIONS = {
    "lofi": [[1, 4, 0, 5], [3, 2, 1, 4], [0, 5, 3, 4], [5, 3, 0, 4], [1, 4, 2, 5], [3, 4, 2, 5]],
    "jazz": [[1, 4, 0, 0], [1, 4, 0, 5], [0, 5, 1, 4], [3, 6, 2, 5], [0, 3, 1, 4]],
    "ambient": [[0, 5, 3, 4], [0, 3, 0, 4], [5, 3, 0, 4], [0, 2, 3, 3], [0, 6, 5, 3]],
    "folk": [[0, 4, 5, 3], [0, 3, 0, 4], [5, 3, 0, 4], [0, 3, 4, 0], [0, 5, 3, 4]],
    "waltz": [[0, 4, 4, 0], [0, 3, 4, 0], [0, 0, 3, 4], [5, 1, 4, 0]],
    "pop": [[0, 4, 5, 3], [5, 3, 0, 4], [0, 5, 3, 4], [3, 4, 0, 5]],
}


class Song:
    def __init__(self, style, seed, key, mode, bpm, beats=4, bars=48, title=""):
        self.style = style
        self.rng = dsp.seed(seed)
        self.key = key
        self.mode = mode
        self.scale = SCALES[mode]
        self.bpm = bpm
        self.beats = beats
        self.bars = bars
        self.title = title
        self.beat = 60.0 / bpm
        self.events = {}  # bus -> list of (time, fn, args, pan)
        self.swing = 0.0

    # --- harmonie -------------------------------------------------------------
    def degree_note(self, deg, octave=0):
        o, d = divmod(deg, 7)
        return self.key + 12 * (o + octave) + self.scale[d]

    def chord(self, deg, size=4, extra9=False):
        notes = [self.degree_note(deg + 2 * i) for i in range(size)]
        if extra9:
            notes.append(self.degree_note(deg + 8))
        return notes

    def voice(self, notes, low=52, high=74):
        out = []
        for n in notes:
            while n < low:
                n += 12
            while n > high:
                n -= 12
            out.append(n)
        return sorted(set(out))

    def scale_notes(self, low, high):
        res = []
        for n in range(low, high + 1):
            if (n - self.key) % 12 in self.scale:
                res.append(n)
        return res

    # --- události -------------------------------------------------------------
    def t(self, bar, beat):
        # Swing: druhá osmina v dobách je posunutá.
        frac = beat % 1.0
        if self.swing and abs(frac - 0.5) < 1e-6:
            beat = beat - 0.5 + 0.5 + self.swing * 0.5
        return (bar * self.beats + beat) * self.beat

    def add(self, bus, time, fn, *args, pan=0.0):
        self.events.setdefault(bus, []).append((time, fn, args, pan))

    # --- render ---------------------------------------------------------------
    def render(self, buses):
        total = self.bars * self.beats * self.beat + 4.0
        n = int(total * SR)
        mix = np.zeros((n, 2), np.float32)
        for bus, evs in self.events.items():
            cfg = buses.get(bus, {})
            buf = np.zeros((n, 2), np.float32)
            jitter = cfg.get("humanize", 0.006)
            for time, fn, args, p in evs:
                sig = fn(*args)
                start = int(max(0.0, time + self.rng.normal(0, jitter)) * SR)
                dsp.place(buf, dsp.pan(sig, p + cfg.get("pan", 0.0)), start)
            if cfg.get("low") or cfg.get("high"):
                buf = dsp.fft_filter(buf, low=cfg.get("low"), high=cfg.get("high"))
            if cfg.get("reverb"):
                buf = dsp.reverb(buf, seconds=cfg.get("rev_len", 2.0), wet=cfg["reverb"])
            mix += buf * cfg.get("gain", 1.0)
        return mix


# --- Vzory ------------------------------------------------------------------------

def make_motif(song, length_beats=8, density=0.5):
    """Rytmus motivu: seznam (start v dobách, délka, krok kontury)."""
    rng = song.rng
    grid = 0.5
    notes = []
    b = 0.0
    while b < length_beats - 0.5:
        if rng.random() < density or b == 0:
            d = rng.choice([0.5, 1.0, 1.0, 1.5, 2.0])
            d = min(d, length_beats - b)
            notes.append((b, d, int(rng.choice([-2, -1, -1, 1, 1, 2, 0, 3, -3]))))
            b += d
        else:
            b += grid
    return notes


def melody(song, bus, inst, chords_per_bar, start_bar, bars, low=64, high=84, vel=0.55,
           density=0.5, motif_len_bars=2, pan=0.0):
    rng = song.rng
    pool = song.scale_notes(low, high)
    motif = make_motif(song, motif_len_bars * song.beats, density)
    alt = make_motif(song, motif_len_bars * song.beats, density)
    cur = pool[len(pool) // 2]
    for bar in range(start_bar, start_bar + bars, motif_len_bars):
        use = motif if ((bar - start_bar) // motif_len_bars) % 4 != 2 else alt
        for (b, d, step) in use:
            abs_bar = bar + int(b // song.beats)
            if abs_bar >= start_bar + bars:
                break
            beat = b % song.beats
            chord = chords_per_bar[abs_bar % len(chords_per_bar)]
            i = int(np.argmin([abs(p - cur) for p in pool]))
            i = int(np.clip(i + step, 0, len(pool) - 1))
            cand = pool[i]
            # Na těžké době přitáhnout k akordickému tónu.
            if beat in (0.0, 2.0) or d >= 1.5:
                tones = [p for p in pool if (p - song.key) % 12 in [(c - song.key) % 12 for c in chord]]
                if tones:
                    cand = min(tones, key=lambda p: abs(p - cand))
            cur = cand
            v = vel * (1.0 if beat == 0 else 0.85) * rng.uniform(0.85, 1.05)
            song.add(bus, song.t(abs_bar, beat), inst, cur, d * song.beat * 0.95, v, pan=pan)


def drum_pattern(song, bus, kind, bar, fill=False):
    b = bar
    if kind == "lofi":
        song.add(bus, song.t(b, 0), ins.kick, 0.8)
        song.add(bus, song.t(b, 2.5 if song.rng.random() < 0.5 else 2.0), ins.kick, 0.6)
        song.add(bus, song.t(b, 1), ins.snare, 0.6)
        song.add(bus, song.t(b, 3), ins.snare, 0.65)
        for e in range(8):
            if song.rng.random() < 0.9:
                song.add(bus, song.t(b, e * 0.5), ins.hat, 0.35 if e % 2 else 0.5, pan=0.2)
        if fill:
            song.add(bus, song.t(b, 3.5), ins.snare, 0.4)
    elif kind == "brush":
        for q in range(4):
            song.add(bus, song.t(b, q), ins.brush, 0.5, 0.25)
            song.add(bus, song.t(b, q + 0.5), ins.brush, 0.3, 0.12)
        song.add(bus, song.t(b, 0), ins.kick, 0.4, True)
        song.add(bus, song.t(b, 2), ins.kick, 0.3, True)
        song.add(bus, song.t(b, 1.5), ins.rim, 0.35)
        song.add(bus, song.t(b, 3), ins.rim, 0.3)
    elif kind == "bossa":
        for e in range(8):
            song.add(bus, song.t(b, e * 0.5), ins.shaker, 0.35 if e % 2 else 0.25, pan=-0.3)
        for x in (0, 1.5, 2, 3.5):
            song.add(bus, song.t(b, x), ins.kick, 0.4, True)
        for x in ((0, 1.5, 3) if bar % 2 == 0 else (1, 2.5)):
            song.add(bus, song.t(b, x), ins.rim, 0.4)
    elif kind == "waltz":
        song.add(bus, song.t(b, 0), ins.kick, 0.5, True)
        song.add(bus, song.t(b, 1), ins.brush, 0.4, 0.2)
        song.add(bus, song.t(b, 2), ins.brush, 0.4, 0.2)
    elif kind == "folk":
        song.add(bus, song.t(b, 0), ins.tom, 43, 0.5)
        song.add(bus, song.t(b, 2), ins.tom, 43, 0.4)
        for e in range(8):
            song.add(bus, song.t(b, e * 0.5), ins.shaker, 0.25)
    elif kind == "synth":
        for q in range(4):
            song.add(bus, song.t(b, q), ins.kick, 0.55 if q % 2 == 0 else 0.0001, True)
        song.add(bus, song.t(b, 1), ins.snare, 0.45, False)
        song.add(bus, song.t(b, 3), ins.snare, 0.45, False)
        for e in range(8):
            song.add(bus, song.t(b, e * 0.5 + 0.5), ins.hat, 0.3, False)
    elif kind == "dub":
        song.add(bus, song.t(b, 2), ins.kick, 0.8)
        song.add(bus, song.t(b, 2), ins.rim, 0.5)
        for e in range(8):
            song.add(bus, song.t(b, e * 0.5), ins.hat, 0.25 if e % 2 == 0 else 0.15)


def comp(song, bus, inst, chord, bar, kind, vel=0.5, pan=0.0):
    t = song.t
    if kind == "sustain":
        for n in chord:
            song.add(bus, t(bar, 0), inst, n, song.beats * song.beat, vel * 0.8, pan=pan)
    elif kind == "lofi":
        for n in chord:
            song.add(bus, t(bar, 0), inst, n, 1.4 * song.beat, vel, pan=pan)
        if song.rng.random() < 0.7:
            for n in chord:
                song.add(bus, t(bar, 2.5), inst, n, 1.2 * song.beat, vel * 0.8, pan=pan)
    elif kind == "bossa":
        for x in (0, 1.5, 3) if bar % 2 == 0 else (0.5, 2, 3.5):
            for k, n in enumerate(chord):
                song.add(bus, t(bar, x) + k * 0.012, inst, n, 0.6 * song.beat, vel, pan=pan)
    elif kind == "arp":
        seq = chord + chord[-2:0:-1]
        steps = song.beats * 2
        for e in range(steps):
            song.add(bus, t(bar, e * 0.5), inst, seq[e % len(seq)], 0.9 * song.beat, vel * (1.0 if e % 2 == 0 else 0.75), pan=pan)
    elif kind == "fingerpick":
        pat = [0, 2, 1, 3, 0, 2, 1, 3]
        for e in range(song.beats * 2):
            song.add(bus, t(bar, e * 0.5), inst, chord[pat[e % 8] % len(chord)], 1.2 * song.beat, vel * (1.0 if e == 0 else 0.7), pan=pan)
    elif kind == "waltz":
        song.add(bus, t(bar, 1), inst, chord[1], 0.8 * song.beat, vel, pan=pan)
        for n in chord[1:]:
            song.add(bus, t(bar, 1), inst, n, 0.7 * song.beat, vel * 0.8, pan=pan)
            song.add(bus, t(bar, 2), inst, n, 0.7 * song.beat, vel * 0.7, pan=pan)
    elif kind == "strum":
        for x, v in ((0, 1.0), (1.5, 0.6), (2, 0.8), (3, 0.6), (3.5, 0.5)):
            for k, n in enumerate(chord):
                song.add(bus, t(bar, x) + k * 0.018, inst, n, 0.9 * song.beat, vel * v, pan=pan)
    elif kind == "offbeat":
        for x in (1, 3):
            for n in chord:
                song.add(bus, t(bar, x), inst, n, 0.4 * song.beat, vel, pan=pan)


def bassline(song, bus, inst, chord_root, next_root, bar, kind, vel=0.7):
    t = song.t
    r = chord_root
    while r > 47:
        r -= 12
    while r < 33:
        r += 12
    if kind == "lofi":
        song.add(bus, t(bar, 0), inst, r, 1.5 * song.beat, vel)
        song.add(bus, t(bar, 2.5), inst, r + (7 if song.rng.random() < 0.5 else 12), 1.0 * song.beat, vel * 0.8)
    elif kind == "walk":
        nr = next_root
        while nr > r + 6:
            nr -= 12
        while nr < r - 6:
            nr += 12
        line = [r, r + song.rng.choice([3, 4]), r + 7, nr + (1 if nr < r else -1)]
        for q in range(song.beats):
            song.add(bus, t(bar, q), inst, line[q % 4], 0.9 * song.beat, vel * (1.0 if q == 0 else 0.85))
    elif kind == "root":
        song.add(bus, t(bar, 0), inst, r, song.beats * song.beat * 0.95, vel)
    elif kind == "bossa":
        song.add(bus, t(bar, 0), inst, r, 1.4 * song.beat, vel)
        song.add(bus, t(bar, 1.5), inst, r + 7, 0.5 * song.beat, vel * 0.8)
        song.add(bus, t(bar, 2), inst, r + 7, 1.4 * song.beat, vel * 0.85)
        song.add(bus, t(bar, 3.5), inst, r, 0.5 * song.beat, vel * 0.8)
    elif kind == "waltz":
        song.add(bus, t(bar, 0), inst, r, 0.9 * song.beat, vel)
    elif kind == "synth":
        for e in range(8):
            song.add(bus, t(bar, e * 0.5), inst, r + (12 if e % 2 else 0), 0.45 * song.beat, vel * 0.8)
    elif kind == "dub":
        song.add(bus, t(bar, 0), inst, r, 1.4 * song.beat, vel)
        song.add(bus, t(bar, 1.5), inst, r + 7, 0.5 * song.beat, vel * 0.8)
        song.add(bus, t(bar, 2.5), inst, r + 10, 0.5 * song.beat, vel * 0.7)
        song.add(bus, t(bar, 3), inst, r + 12, 0.9 * song.beat, vel * 0.8)


# --- Styly --------------------------------------------------------------------------

STYLE = {
    # styl: nástroje, vzory, hustota, efekty
    "lofi": dict(prog="lofi", comp=("epiano", "lofi"), bass=("bass", "lofi"), drums="lofi",
                 lead=["lead", "vibes", "flute", "pluck"], lead_range=(64, 81), density=0.45,
                 swing=0.18, bars_per_chord=1, size=4, ext9=True, fx="lofi"),
    "jazzcafe": dict(prog="jazz", comp=("pluck", "bossa"), bass=("upright", "bossa"), drums="bossa",
                     lead=["vibes", "flute", "piano"], lead_range=(65, 86), density=0.5,
                     swing=0.0, bars_per_chord=1, size=4, ext9=True, fx="warm"),
    "ambient": dict(prog="ambient", comp=("pad", "pad"), bass=None, drums=None,
                    lead=["bell", "musicbox", "vibes"], lead_range=(67, 91), density=0.22,
                    swing=0.0, bars_per_chord=2, size=4, ext9=True, fx="dream"),
    "shanty": dict(prog="waltz", comp=("accordion", "waltz"), bass=("upright", "waltz"), drums="waltz",
                   lead=["accordion", "flute"], lead_range=(64, 84), density=0.6, swing=0.0,
                   bars_per_chord=1, size=3, ext9=False, fx="old", beats=3),
    "folk": dict(prog="folk", comp=("pluck", "fingerpick"), bass=("upright", "root"), drums="folk",
                 lead=["flute", "pluck"], lead_range=(64, 86), density=0.45, swing=0.0,
                 bars_per_chord=1, size=3, ext9=False, fx="warm"),
    "synthwave": dict(prog="pop", comp=("pad", "pad"), bass=("bass", "synth"), drums="synth",
                      lead=["lead"], lead_range=(64, 84), density=0.45, swing=0.0, arp="chip",
                      bars_per_chord=1, size=3, ext9=False, fx="dream"),
    "jazzpiano": dict(prog="jazz", comp=("piano", "lofi"), bass=("upright", "walk"), drums="brush",
                      lead=["piano"], lead_range=(64, 88), density=0.6, swing=0.3,
                      bars_per_chord=1, size=4, ext9=True, fx="old"),
    "lullaby": dict(prog="folk", comp=("musicbox", "arp"), bass=None, drums=None,
                    lead=["musicbox"], lead_range=(72, 93), density=0.35, swing=0.0,
                    bars_per_chord=1, size=3, ext9=False, fx="dream", beats=3),
    "dub": dict(prog="lofi", comp=("epiano", "offbeat"), bass=("bass", "dub"), drums="dub",
                lead=["lead", "vibes"], lead_range=(62, 79), density=0.35, swing=0.1,
                bars_per_chord=2, size=3, ext9=False, fx="lofi"),
    "pianosolo": dict(prog="ambient", comp=("piano", "arp"), bass=None, drums=None,
                      lead=["piano"], lead_range=(67, 88), density=0.35, swing=0.0,
                      bars_per_chord=1, size=3, ext9=True, fx="warm"),
    "chiplull": dict(prog="pop", comp=("chip", "arp"), bass=("chip", "root"), drums=None,
                     lead=["chip"], lead_range=(67, 86), density=0.5, swing=0.0,
                     bars_per_chord=1, size=3, ext9=False, fx="warm"),
    "ballad": dict(prog="pop", comp=("pluck", "strum"), bass=("upright", "root"), drums="brush",
                   lead=["lead", "flute"], lead_range=(62, 81), density=0.4, swing=0.0,
                   bars_per_chord=1, size=3, ext9=False, fx="warm"),
}

FX_BUSES = {
    "lofi": dict(comp=dict(gain=0.9, high=4200, reverb=0.2), bass=dict(gain=0.59, high=1500),
                 drums=dict(gain=0.75, high=6000, reverb=0.08), lead=dict(gain=1.26, high=5000, reverb=0.3, pan=0.15),
                 arp=dict(gain=1.00, reverb=0.3)),
    "warm": dict(comp=dict(gain=0.85, reverb=0.18, pan=-0.15), bass=dict(gain=0.55, high=2500),
                 drums=dict(gain=0.6, reverb=0.1), lead=dict(gain=1.26, reverb=0.25, pan=0.15),
                 arp=dict(gain=1.00, reverb=0.3)),
    "dream": dict(comp=dict(gain=1.0, reverb=0.45, rev_len=4.0), bass=dict(gain=0.52, high=1200),
                  drums=dict(gain=0.5, reverb=0.2), lead=dict(gain=1.08, reverb=0.55, rev_len=4.5),
                  arp=dict(gain=0.88, reverb=0.5, rev_len=3.0)),
    "old": dict(comp=dict(gain=0.9, reverb=0.15), bass=dict(gain=0.55), drums=dict(gain=0.6, reverb=0.1),
                lead=dict(gain=1.35, reverb=0.2), arp=dict(gain=1.00)),
}


def compose(style_name, seed, key, mode, bpm, bars=48, title=""):
    st = STYLE[style_name]
    beats = st.get("beats", 4)
    song = Song(style_name, seed, key, mode, bpm, beats=beats, bars=bars, title=title)
    song.swing = st["swing"]
    rng = song.rng
    progs = PROGRESSIONS[st["prog"]]
    prog_a = progs[int(rng.integers(len(progs)))]
    prog_b = progs[int(rng.integers(len(progs)))]
    bpc = st["bars_per_chord"]
    lead_inst = ins.INSTRUMENTS[rng.choice(st["lead"])]

    # Struktura: intro 4 | A 8 | B 8 | A 8 | break 4 | B 8 | outro 4 (+zbytek)
    sections = [("intro", 4), ("A", 8), ("B", 8), ("A", 8), ("break", 4), ("B", 8), ("outro", 4)]
    total = sum(s[1] for s in sections)
    scale_f = bars / total
    sections = [(n, max(2, int(round(b * scale_f)))) for n, b in sections]
    song.bars = sum(b for _, b in sections)

    chords_per_bar = []
    roots = []
    for name, nb in sections:
        prog = prog_b if name == "B" else prog_a
        for i in range(nb):
            deg = prog[(i // bpc) % len(prog)]
            chords_per_bar.append(song.voice(song.chord(deg, st["size"], st["ext9"] and rng.random() < 0.6)))
            roots.append(song.degree_note(deg, -1))

    comp_inst_name, comp_kind = st["comp"]
    bar = 0
    for name, nb in sections:
        for i in range(nb):
            ch = chords_per_bar[bar]
            nxt = roots[(bar + 1) % len(roots)]
            if comp_inst_name == "pad":
                if i % bpc == 0:
                    song.add("comp", song.t(bar, 0), ins.pad, ch, bpc * beats * song.beat, 0.6 if name != "intro" else 0.45,
                             0.5 if style_name == "ambient" else 0.35, 1.2)
            else:
                comp(song, "comp", ins.INSTRUMENTS[comp_inst_name], ch, bar, comp_kind,
                     vel=0.5 if name not in ("intro", "outro", "break") else 0.38)
            if st.get("arp") and name in ("A", "B"):
                comp(song, "arp", ins.INSTRUMENTS[st["arp"]], [n + 12 for n in ch], bar, "arp", vel=0.35)
            if st["bass"] and name not in ("intro", "break"):
                bi, bk = st["bass"]
                bassline(song, "bass", ins.INSTRUMENTS[bi], roots[bar], nxt, bar, bk)
            if st["drums"] and name in ("A", "B"):
                drum_pattern(song, "drums", st["drums"], bar, fill=(i == nb - 1))
            bar += 1
        start = bar - nb
        if name in ("A", "B") or (style_name in ("ambient", "lullaby", "pianosolo") and name != "intro"):
            dens = st["density"] * (1.15 if name == "B" else 1.0)
            lo, hi = st["lead_range"]
            melody(song, "lead", lead_inst, chords_per_bar, start, nb, lo + (3 if name == "B" else 0), hi,
                   density=dens, vel=0.55)
        if style_name == "ambient":
            # Nízký dron pod vším.
            song.add("bass", song.t(start, 0), ins.pad, [roots[start]], nb * beats * song.beat, 0.5, 0.15, 3.0)

    buses = FX_BUSES[st["fx"]]
    mix = song.render(buses)
    fx = st["fx"]
    if fx == "lofi":
        mix = dsp.wow_flutter(mix, depth=0.0025, rate=0.5)
        cr = dsp.vinyl_crackle(len(mix), density=5.0, level=0.06)
        mix += np.stack([cr, cr], axis=1)
        mix = dsp.fft_filter(mix, low=40.0, high=9000.0)
    elif fx == "old":
        mix = dsp.fft_filter(mix, low=90.0, high=7000.0)
    else:
        mix = dsp.fft_filter(mix, low=35.0)
    mix = dsp.soft_clip(dsp.normalize(mix, 0.9), 1.4)
    end = int((song.bars * beats * song.beat + 2.5) * SR)
    mix = dsp.fade(mix[:end], 1.5, 3.0)
    return dsp.normalize(mix, 0.85)
