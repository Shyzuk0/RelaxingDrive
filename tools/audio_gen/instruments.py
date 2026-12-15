"""Syntetické nástroje. Každá funkce vrací mono notu (float32) dané délky."""
import numpy as np

from dsp import SR, adsr, exp_decay, fft_filter, midi_hz, white
import dsp


def _t(n):
    return np.arange(n, dtype=np.float32) / SR


def epiano(note, dur, vel=0.7):
    """Elektrické piano (FM, zvon na začátku, měkké tělo)."""
    n = int((dur + 0.6) * SR)
    t = _t(n)
    f = float(midi_hz(note))
    idx = (1.6 * vel + 0.4) * exp_decay(n, 0.25)
    mod = np.sin(2 * np.pi * f * t) * idx
    car = np.sin(2 * np.pi * f * t + mod)
    tine = np.sin(2 * np.pi * f * 14.0 * t) * exp_decay(n, 0.02) * 0.08
    env = exp_decay(n, 0.9 + 60.0 / (f + 60.0)) * adsr(n, 0.004, 0.0, 1.0, 0.25)
    rel = np.ones(n, np.float32)
    k = int(dur * SR)
    if k < n:
        rel[k:] = np.exp(-np.arange(n - k) / (0.12 * SR))
    trem = 1.0 + 0.12 * np.sin(2 * np.pi * 4.5 * t)
    return ((car + tine) * env * rel * trem * vel * 0.35).astype(np.float32)


def piano(note, dur, vel=0.7):
    """Měkké piano: několik harmonických s různým útlumem."""
    n = int((dur + 1.0) * SR)
    t = _t(n)
    f = float(midi_hz(note))
    s = np.zeros(n, np.float32)
    for h, a in [(1, 1.0), (2, 0.5), (3, 0.28), (4, 0.15), (5, 0.08), (6, 0.04)]:
        inh = 1.0 + 0.0004 * h * h
        s += a * np.sin(2 * np.pi * f * h * inh * t) * exp_decay(n, 1.6 / h ** 0.7 * (300.0 / (f + 150.0)) + 0.15)
    hammer = fft_filter(white(n) * exp_decay(n, 0.004), low=800.0, high=5000.0) * 0.05
    rel = np.ones(n, np.float32)
    k = int(dur * SR)
    if k < n:
        rel[k:] = np.exp(-np.arange(n - k) / (0.18 * SR))
    env = adsr(n, 0.003, 0.0, 1.0, 0.05)
    return ((s * 0.3 + hammer) * env * rel * vel).astype(np.float32)


def pluck(note, dur, vel=0.7, bright=0.5, decay=0.996):
    """Kytara (Karplus-Strong, počítané po periodách – rychlé v numpy)."""
    f = float(midi_hz(note))
    p = max(2, int(SR / f))
    n = int((dur + 0.8) * SR)
    blocks = n // p + 2
    buf = np.zeros(blocks * p, np.float32)
    exc = white(p) * vel
    exc = fft_filter(np.tile(exc, 4), high=1500 + 6000 * bright)[:p]
    buf[:p] = exc
    for b in range(1, blocks):
        prev = buf[(b - 1) * p: b * p]
        shifted = np.concatenate([prev[1:], prev[-1:]])
        buf[b * p:(b + 1) * p] = decay * 0.5 * (prev + shifted)
    out = buf[:n]
    k = int(dur * SR)
    if k < n:
        out[k:] *= np.exp(-np.arange(n - k) / (0.08 * SR)).astype(np.float32)
    out = fft_filter(out, low=70.0)
    return (out * 0.5).astype(np.float32)


def vibes(note, dur, vel=0.7):
    n = int((dur + 1.5) * SR)
    t = _t(n)
    f = float(midi_hz(note))
    s = np.sin(2 * np.pi * f * t) + 0.25 * np.sin(2 * np.pi * f * 4.0 * t) * exp_decay(n, 0.3)
    trem = 1.0 + 0.25 * np.sin(2 * np.pi * 5.5 * t)
    env = exp_decay(n, 1.4) * adsr(n, 0.002, 0.0, 1.0, 0.1)
    return (s * env * trem * vel * 0.3).astype(np.float32)


def bell(note, dur, vel=0.6):
    """Skleněný zvonek / hrací skříňka (FM s neharmonickým poměrem)."""
    n = int((dur + 2.5) * SR)
    t = _t(n)
    f = float(midi_hz(note))
    mod = np.sin(2 * np.pi * f * 3.5 * t) * 2.0 * exp_decay(n, 0.4)
    s = np.sin(2 * np.pi * f * t + mod) * exp_decay(n, 1.8)
    s += 0.3 * np.sin(2 * np.pi * f * 2.76 * t) * exp_decay(n, 0.6)
    return (s * adsr(n, 0.002, 0, 1, 0.2) * vel * 0.22).astype(np.float32)


def musicbox(note, dur, vel=0.6):
    n = int((dur + 1.2) * SR)
    t = _t(n)
    f = float(midi_hz(note))
    s = np.sin(2 * np.pi * f * t) + 0.4 * np.sin(2 * np.pi * f * 5.4 * t) * exp_decay(n, 0.08)
    s += 0.2 * np.sin(2 * np.pi * f * 2.0 * t)
    return (s * exp_decay(n, 0.7) * adsr(n, 0.001, 0, 1, 0.1) * vel * 0.25).astype(np.float32)


def _saw_additive(f, t, harmonics=12, detune=0.0):
    s = np.zeros_like(t)
    for h in range(1, harmonics + 1):
        if f * h > SR * 0.45:
            break
        s += np.sin(2 * np.pi * f * h * (1.0 + detune) * t) / h
    return s


def pad(notes, dur, vel=0.5, bright=0.5, attack=1.5):
    """Měkký pad z akordu (rozladěné pily, tlumené)."""
    n = int((dur + attack) * SR)
    t = _t(n)
    s = np.zeros(n, np.float32)
    for note in notes:
        f = float(midi_hz(note))
        for d in (-0.004, 0.0, 0.0045):
            s += _saw_additive(f, t + dsp.RNG.uniform(0, 1), harmonics=int(4 + 8 * bright), detune=d)
    s = fft_filter(s, high=600 + 2200 * bright)
    env = adsr(n, attack, 0.0, 1.0, attack)
    return (s * env * vel * 0.05 / max(1, len(notes)) ** 0.5).astype(np.float32)


def bass(note, dur, vel=0.7):
    n = int((dur + 0.15) * SR)
    t = _t(n)
    f = float(midi_hz(note))
    s = np.sin(2 * np.pi * f * t) + 0.25 * np.sin(4 * np.pi * f * t) + 0.08 * np.sin(6 * np.pi * f * t)
    env = adsr(n, 0.008, 0.25, 0.75, 0.1) * exp_decay(n, 1.2)
    return (s * env * vel * 0.45).astype(np.float32)


def upright(note, dur, vel=0.7):
    """Kontrabas (pizzicato)."""
    n = int((dur + 0.3) * SR)
    t = _t(n)
    f = float(midi_hz(note))
    s = np.sin(2 * np.pi * f * t) + 0.5 * np.sin(4 * np.pi * f * t) * exp_decay(n, 0.15) \
        + 0.2 * np.sin(6 * np.pi * f * t) * exp_decay(n, 0.08)
    thump = fft_filter(white(n) * exp_decay(n, 0.01), high=900.0) * 0.3
    env = exp_decay(n, 0.5) * adsr(n, 0.004, 0, 1, 0.08)
    return ((s + thump) * env * vel * 0.5).astype(np.float32)


def accordion(note, dur, vel=0.6):
    n = int((dur + 0.1) * SR)
    t = _t(n)
    f = float(midi_hz(note))
    s = np.zeros(n, np.float32)
    for d in (-0.003, 0.003):
        ph = 2 * np.pi * f * (1 + d) * t
        s += np.tanh(3.0 * np.sin(ph)) + 0.3 * np.sin(2 * ph)
    s = fft_filter(s, low=150.0, high=3500.0)
    env = adsr(n, 0.05, 0.1, 0.85, 0.08)
    return (s * env * vel * 0.12).astype(np.float32)


def flute(note, dur, vel=0.6):
    n = int((dur + 0.15) * SR)
    t = _t(n)
    f = float(midi_hz(note))
    vib = 1.0 + 0.006 * np.sin(2 * np.pi * 5.0 * t) * np.clip(t / 0.4, 0, 1)
    ph = 2 * np.pi * f * np.cumsum(vib) / SR
    s = np.sin(ph) + 0.12 * np.sin(2 * ph) + 0.05 * np.sin(3 * ph)
    breath = fft_filter(white(n), low=f * 0.8, high=f * 3.0) * 0.12
    env = adsr(n, 0.07, 0.1, 0.85, 0.12)
    return ((s + breath) * env * vel * 0.25).astype(np.float32)


def soft_lead(note, dur, vel=0.6):
    """Jemný syntezátor (trojúhelník s vibratem)."""
    n = int((dur + 0.2) * SR)
    t = _t(n)
    f = float(midi_hz(note))
    vib = 1.0 + 0.004 * np.sin(2 * np.pi * 5.5 * t) * np.clip((t - 0.2) / 0.4, 0, 1)
    ph = 2 * np.pi * f * np.cumsum(vib) / SR
    s = np.zeros(n, np.float32)
    for h in (1, 3, 5, 7):
        s += ((-1) ** ((h - 1) // 2)) * np.sin(h * ph) / (h * h)
    env = adsr(n, 0.03, 0.2, 0.7, 0.15)
    return (s * env * vel * 0.3).astype(np.float32)


def chip(note, dur, vel=0.5):
    """Měkký "chiptune" čtverec (ukolébavka)."""
    n = int((dur + 0.05) * SR)
    t = _t(n)
    f = float(midi_hz(note))
    s = np.tanh(4 * np.sin(2 * np.pi * f * t))
    s = fft_filter(s, high=3000.0)
    return (s * adsr(n, 0.005, 0.1, 0.6, 0.05) * vel * 0.1).astype(np.float32)


INSTRUMENTS = {
    "epiano": epiano, "piano": piano, "pluck": pluck, "vibes": vibes, "bell": bell,
    "musicbox": musicbox, "bass": bass, "upright": upright, "accordion": accordion,
    "flute": flute, "lead": soft_lead, "chip": chip,
}


# --- Bicí --------------------------------------------------------------------------

def kick(vel=0.8, soft=False):
    n = int(0.45 * SR)
    t = _t(n)
    f = 48 + 90 * np.exp(-t / 0.035)
    ph = 2 * np.pi * np.cumsum(f) / SR
    s = np.sin(ph) * exp_decay(n, 0.18 if not soft else 0.12)
    click = fft_filter(white(n) * exp_decay(n, 0.002), low=1500.0) * (0.1 if not soft else 0.03)
    return ((s + click) * vel * 0.8).astype(np.float32)


def snare(vel=0.7, lofi=True):
    n = int(0.3 * SR)
    t = _t(n)
    tone = np.sin(2 * np.pi * 190 * t) * exp_decay(n, 0.05) * 0.5
    nz = fft_filter(white(n), low=1200.0, high=7000.0 if lofi else 11000.0) * exp_decay(n, 0.07)
    return ((tone + nz * 0.6) * vel * 0.5).astype(np.float32)


def rim(vel=0.6):
    n = int(0.08 * SR)
    t = _t(n)
    s = np.sin(2 * np.pi * 1700 * t) * exp_decay(n, 0.008) + fft_filter(white(n), low=2000.0) * exp_decay(n, 0.004) * 0.5
    return (s * vel * 0.35).astype(np.float32)


def hat(vel=0.5, open_=False):
    n = int((0.25 if open_ else 0.06) * SR)
    s = fft_filter(white(n), low=7000.0) * exp_decay(n, 0.09 if open_ else 0.015)
    return (s * vel * 0.3).astype(np.float32)


def brush(vel=0.5, length=0.18):
    n = int(length * SR)
    env = adsr(n, length * 0.4, 0, 1, length * 0.6)
    s = fft_filter(white(n), low=2500.0, high=9000.0) * env
    return (s * vel * 0.18).astype(np.float32)


def shaker(vel=0.4):
    n = int(0.09 * SR)
    env = adsr(n, 0.02, 0, 1, 0.07)
    return (fft_filter(white(n), low=5000.0, high=12000.0) * env * vel * 0.2).astype(np.float32)


def tom(note=45, vel=0.6):
    n = int(0.5 * SR)
    t = _t(n)
    f = float(midi_hz(note)) * (1 + 0.5 * np.exp(-t / 0.03))
    ph = 2 * np.pi * np.cumsum(f) / SR
    return (np.sin(ph) * exp_decay(n, 0.2) * vel * 0.5).astype(np.float32)
