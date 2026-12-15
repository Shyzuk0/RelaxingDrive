"""Zvuky přírody, počasí, kroků a drobností (vše vygenerované => CC0).

Spuštění (z kořene repa):  python3 tools/audio_gen/build_sfx.py [jen_nazev ...]
Výstup: assets/sfx/<nazev>.ogg  (smyčky končí na _loop)
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import dsp  # noqa: E402
from dsp import SR, adsr, exp_decay, fft_filter, white, pink, brown  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "sfx")


def T(n):
    return np.arange(n, dtype=np.float32) / SR


def slow_lfo(n, rate, depth, base=1.0):
    t = T(n)
    ph = dsp.RNG.uniform(0, 6.28, 3)
    v = np.sin(2 * np.pi * rate * t + ph[0]) * 0.6 + np.sin(2 * np.pi * rate * 2.7 * t + ph[1]) * 0.3 \
        + np.sin(2 * np.pi * rate * 0.37 * t + ph[2]) * 0.4
    return (base + depth * v / 1.3).astype(np.float32)


def stereo_decor(make, n):
    return np.stack([make(n), make(n)], axis=1)


# --- Smyčky --------------------------------------------------------------------------

def wind(n, strong=False):
    def one(n):
        x = pink(n)
        cut = slow_lfo(n, 0.07, 250 if not strong else 500, 450 if not strong else 900)
        y = dsp.tv_lowpass(x, cut)
        return y * slow_lfo(n, 0.05, 0.45, 1.0)
    return stereo_decor(one, n) * (0.35 if not strong else 0.5)


def leaves(n):
    def one(n):
        x = fft_filter(white(n), low=1500.0, high=7000.0)
        g = np.clip(slow_lfo(n, 0.12, 1.2, 0.4), 0, None)
        g *= np.clip(slow_lfo(n, 1.3, 0.6, 0.7), 0, None)
        return x * g * 0.25
    return stereo_decor(one, n)


def bubbles(n, rate, fmin, fmax, level, tau=0.015):
    out = np.zeros(n, np.float32)
    count = int(n / SR * rate)
    for _ in range(count):
        L = int(SR * 0.05)
        t = T(L)
        f0 = dsp.RNG.uniform(fmin, fmax)
        f = f0 * (1 + 2.5 * t / 0.05)
        s = np.sin(2 * np.pi * np.cumsum(f) / SR) * exp_decay(L, tau) * dsp.RNG.uniform(0.3, 1.0)
        dsp.place(out, s, int(dsp.RNG.integers(0, n - L)))
    return out * level


def stream(n):
    def one(n):
        base = fft_filter(white(n), low=300.0, high=3500.0) * 0.15
        return base * slow_lfo(n, 0.3, 0.2) + bubbles(n, 90, 500, 1400, 0.25)
    return stereo_decor(one, n)


def lake_lap(n):
    def one(n):
        out = np.zeros(n, np.float32)
        tt = 0
        while tt < n:
            L = int(SR * dsp.RNG.uniform(0.6, 1.4))
            env = adsr(L, 0.15, 0.0, 1.0, L / SR * 0.7)
            s = fft_filter(white(L), low=200.0, high=1600.0) * env * dsp.RNG.uniform(0.2, 0.5)
            dsp.place(out, s, tt)
            tt += int(SR * dsp.RNG.uniform(0.9, 2.2))
        return out + bubbles(n, 8, 300, 800, 0.1, 0.03)
    return stereo_decor(one, n) * 0.8


def surf(n):
    def one(n):
        x = pink(n)
        out = np.zeros(n, np.float32)
        tt = 0
        env = np.zeros(n, np.float32)
        cut = np.full(n, 400.0, np.float32)
        while tt < n:
            L = int(SR * dsp.RNG.uniform(5.0, 8.0))
            e = adsr(L, L / SR * 0.35, 0.0, 1.0, L / SR * 0.6) * dsp.RNG.uniform(0.6, 1.0)
            end = min(n, tt + L)
            env[tt:end] = np.maximum(env[tt:end], e[: end - tt])
            tt += int(L * dsp.RNG.uniform(0.6, 0.85))
        cut = 300 + 2600 * env
        out = dsp.tv_lowpass(x, cut) * (0.15 + env)
        return out * 0.45
    return stereo_decor(one, n)


def rain(n, heavy=False):
    def one(n):
        bed = fft_filter(pink(n), low=400.0, high=9000.0) * (0.12 if not heavy else 0.22)
        drops = np.zeros(n, np.float32)
        count = int(n / SR * (180 if not heavy else 600))
        pos = dsp.RNG.integers(0, n - 200, count)
        amps = dsp.RNG.exponential(0.3, count).astype(np.float32)
        drops[pos] = amps
        drops = fft_filter(drops, low=1500.0, high=10000.0)
        return bed * slow_lfo(n, 0.1, 0.15) + drops * 0.5
    return stereo_decor(one, n)


def rain_roof(n, car=False):
    def one(n):
        out = np.zeros(n, np.float32)
        count = int(n / SR * (260 if not car else 380))
        L = int(SR * 0.03)
        f0 = 700.0 if not car else 1300.0
        tick = np.sin(2 * np.pi * f0 * T(L)) * exp_decay(L, 0.004 if not car else 0.006)
        tick += fft_filter(white(L), low=800.0, high=5000.0) * exp_decay(L, 0.002) * 0.6
        pos = dsp.RNG.integers(0, n - L, count)
        for p, a in zip(pos, dsp.RNG.exponential(0.3, count)):
            out[p:p + L] += tick * a
        bed = fft_filter(pink(n), low=150.0, high=2500.0) * 0.08
        return out * 0.6 + bed
    return stereo_decor(one, n)


def drips(n):
    def one(n):
        out = np.zeros(n, np.float32)
        count = int(n / SR * 3.5)
        for _ in range(count):
            L = int(SR * 0.08)
            f0 = dsp.RNG.uniform(900, 2200)
            f = f0 * (1 + 0.8 * T(L) / 0.08)
            s = np.sin(2 * np.pi * np.cumsum(f) / SR) * exp_decay(L, 0.012)
            dsp.place(out, s * dsp.RNG.uniform(0.15, 0.4), int(dsp.RNG.integers(0, n - L)))
        return out + fft_filter(white(n), low=2000, high=8000) * 0.01
    return stereo_decor(one, n)


def crickets(n):
    def one(n):
        out = np.zeros(n, np.float32)
        for _ in range(4):
            f = dsp.RNG.uniform(3900, 4800)
            chirp_rate = dsp.RNG.uniform(1.0, 2.2)
            pulse_rate = dsp.RNG.uniform(25, 40)
            t = T(n)
            ph = dsp.RNG.uniform(0, 6)
            gate = (np.sin(2 * np.pi * chirp_rate * t + ph) > 0.3).astype(np.float32)
            gate = fft_filter(gate, high=60.0)
            pulse = np.clip(np.sin(2 * np.pi * pulse_rate * t), 0, None) ** 2
            out += np.sin(2 * np.pi * f * t) * pulse * gate * dsp.RNG.uniform(0.04, 0.1)
        return out
    return stereo_decor(one, n)


def grasshoppers(n):
    def one(n):
        out = np.zeros(n, np.float32)
        tt = int(dsp.RNG.integers(0, SR))
        while tt < n:
            L = int(SR * dsp.RNG.uniform(1.0, 3.0))
            nz = fft_filter(white(L), low=6000.0, high=11000.0)
            buzz = np.clip(np.sin(2 * np.pi * 18 * T(L)), 0, None)
            dsp.place(out, nz * buzz * adsr(L, 0.2, 0, 1, 0.3) * 0.08, tt)
            tt += L + int(SR * dsp.RNG.uniform(0.5, 4.0))
        return out
    return stereo_decor(one, n)


def frogs(n):
    def one(n):
        out = np.zeros(n, np.float32)
        tt = int(dsp.RNG.integers(0, SR))
        while tt < n:
            reps = int(dsp.RNG.integers(2, 6))
            f0 = dsp.RNG.uniform(180, 420)
            for r in range(reps):
                L = int(SR * 0.16)
                t = T(L)
                pulses = np.clip(np.sin(2 * np.pi * dsp.RNG.uniform(35, 60) * t), 0, None) ** 3
                carrier = np.sin(2 * np.pi * f0 * t) + 0.5 * np.sin(2 * np.pi * f0 * 2.02 * t)
                s = carrier * pulses * adsr(L, 0.02, 0, 1, 0.05) * 0.25
                dsp.place(out, s, tt + r * int(SR * 0.22))
            tt += int(SR * dsp.RNG.uniform(0.8, 3.5))
        return fft_filter(out, low=120.0, high=2500.0)
    return stereo_decor(one, n)


def radio_static(n):
    x = fft_filter(white(n), low=300.0, high=6000.0) * 0.3
    crackle = np.zeros(n, np.float32)
    pos = dsp.RNG.integers(0, n, int(n / SR * 30))
    crackle[pos] = dsp.RNG.uniform(-1, 1, len(pos))
    x += fft_filter(crackle, low=1000.0) * 0.6
    whistle = np.sin(2 * np.pi * np.cumsum(1200 + 300 * np.sin(2 * np.pi * 0.3 * T(n))) / SR) * 0.03
    return x * slow_lfo(n, 2.0, 0.3) + whistle


def tape_hiss(n):
    return fft_filter(white(n), low=2500.0, high=12000.0) * 0.05 + fft_filter(pink(n), high=200) * 0.02


def vinyl_loop(n):
    return dsp.vinyl_crackle(n, density=14.0, level=0.35) + fft_filter(brown(n), high=120.0) * 0.03 \
        * np.clip(np.sin(2 * np.pi * (33.3 / 60.0) * T(n)), 0, None)


# --- Jednorázové zvuky ------------------------------------------------------------------

def bird(kind):
    rng = dsp.RNG
    parts = []
    if kind == 0:  # trylek sýkorky "ci-ta ci-ta"
        for _ in range(int(rng.integers(3, 6))):
            for f0, f1, d in ((5200, 4800, 0.07), (3600, 3300, 0.09)):
                parts.append((f0, f1, d, 0.04))
    elif kind == 1:  # kos – flétnová melodie
        for _ in range(int(rng.integers(4, 8))):
            f0 = rng.uniform(1600, 2800)
            parts.append((f0, f0 * rng.uniform(0.85, 1.2), rng.uniform(0.08, 0.2), rng.uniform(0.02, 0.08)))
    elif kind == 2:  # rychlé cvrlikání
        for _ in range(int(rng.integers(8, 16))):
            f0 = rng.uniform(4000, 6500)
            parts.append((f0, f0 - rng.uniform(800, 2000), 0.025, 0.02))
    elif kind == 3:  # kukačka v dálce
        parts = [(740, 700, 0.18, 0.12), (590, 570, 0.3, 0.6)] * 2
    elif kind == 4:  # pěnkava – zrychlující trylek
        d = 0.08
        for i in range(12):
            parts.append((3800 - i * 60, 3000 - i * 40, d, d * 0.3))
            d *= 0.92
        parts.append((2500, 4200, 0.25, 0.0))
    else:  # holub/hrdlička – měkké houkání
        parts = [(520, 480, 0.35, 0.1), (560, 500, 0.5, 0.15), (480, 450, 0.3, 0.4)]
    out = []
    for f0, f1, d, gap in parts:
        L = int(SR * d)
        t = T(L)
        f = f0 + (f1 - f0) * t / d
        vib = 1 + (0.02 * np.sin(2 * np.pi * 60 * t) if kind in (1, 2) else 0)
        s = np.sin(2 * np.pi * np.cumsum(f * vib) / SR)
        if kind in (3, 5):
            s = s + 0.3 * np.sin(2 * np.pi * np.cumsum(2 * f) / SR)
        s *= np.sin(np.pi * np.linspace(0, 1, L)) ** 0.8
        out.append(s.astype(np.float32))
        out.append(np.zeros(int(SR * gap), np.float32))
    x = np.concatenate(out + [np.zeros(int(SR * 0.6), np.float32)])
    return dsp.reverb(x, 1.2, 0.18, stereo=False)[:, 0] * 0.5


def woodpecker():
    out = np.zeros(int(SR * 2.0), np.float32)
    L = int(SR * 0.03)
    hit = fft_filter(white(L), low=600.0, high=3000.0) * exp_decay(L, 0.004) + np.sin(2 * np.pi * 900 * T(L)) * exp_decay(L, 0.006)
    count = int(dsp.RNG.integers(12, 22))
    for i in range(count):
        dsp.place(out, hit * (1 - i / count * 0.5), int(SR * (0.1 + i * 0.055)))
    return dsp.reverb(out, 1.5, 0.3, stereo=False)[:, 0] * 0.6


def gull():
    out = []
    for _ in range(int(dsp.RNG.integers(2, 5))):
        L = int(SR * dsp.RNG.uniform(0.25, 0.45))
        t = T(L)
        f = 1500 - 700 * t / (L / SR) + 80 * np.sin(2 * np.pi * 12 * t)
        ph = 2 * np.pi * np.cumsum(f) / SR
        s = np.tanh(2.5 * np.sin(ph)) + 0.4 * np.sin(2 * ph)
        s = dsp.peak_eq(s, 2600, 6, 2.0)
        out.append(fft_filter(s, low=600, high=5000) * adsr(L, 0.03, 0, 1, 0.1) * 0.3)
        out.append(np.zeros(int(SR * dsp.RNG.uniform(0.08, 0.3)), np.float32))
    x = np.concatenate(out + [np.zeros(int(SR * 0.8), np.float32)])
    return dsp.reverb(x, 2.0, 0.25, stereo=False)[:, 0]


def church_bell():
    L = int(SR * 9.0)
    t = T(L)
    f = 196.0
    s = np.zeros(L, np.float32)
    for r, a, tau in ((0.5, 0.6, 5.0), (1.0, 1.0, 3.5), (1.19, 0.5, 2.5), (1.5, 0.4, 2.0), (2.0, 0.35, 1.5),
                      (2.51, 0.2, 1.0), (3.01, 0.12, 0.8)):
        s += a * np.sin(2 * np.pi * f * r * t) * exp_decay(L, tau)
    s *= adsr(L, 0.003, 0, 1, 0.5)
    s = fft_filter(s, high=2500.0)
    return dsp.reverb(s * 0.25, 3.0, 0.4, stereo=False)[:, 0]


def dog_bark():
    out = []
    for _ in range(int(dsp.RNG.integers(1, 4))):
        L = int(SR * 0.18)
        t = T(L)
        f = 380 + 180 * np.exp(-t / 0.05)
        ph = 2 * np.pi * np.cumsum(f) / SR
        s = np.tanh(3 * np.sin(ph)) + fft_filter(white(L), low=500, high=3000) * 0.3
        s = dsp.peak_eq(s, 900, 9, 1.5)
        out.append(fft_filter(s, low=200, high=2000) * adsr(L, 0.01, 0.05, 0.6, 0.08) * 0.35)
        out.append(np.zeros(int(SR * 0.25), np.float32))
    x = np.concatenate(out + [np.zeros(int(SR), np.float32)])
    return dsp.reverb(x, 2.5, 0.5, stereo=False)[:, 0]


def rooster():
    segs = [(500, 700, 0.15), (700, 900, 0.2), (900, 850, 0.45), (850, 500, 0.35)]
    out = []
    for f0, f1, d in segs:
        L = int(SR * d)
        t = T(L)
        f = f0 + (f1 - f0) * t / d
        ph = 2 * np.pi * np.cumsum(f) / SR
        s = np.tanh(2 * np.sin(ph)) + 0.4 * np.sin(2 * ph)
        out.append(dsp.peak_eq(s, 1800, 8, 1.5) * 0.25)
    x = np.concatenate(out)
    x *= adsr(len(x), 0.02, 0, 1, 0.2)
    x = fft_filter(x, low=300, high=4000)
    return dsp.reverb(np.concatenate([x, np.zeros(SR, np.float32)]), 2.0, 0.4, stereo=False)[:, 0]


def owl():
    out = []
    for f0, d, gap in ((380, 0.35, 0.5), (360, 0.15, 0.08), (370, 0.15, 0.08), (350, 0.7, 0.2)):
        L = int(SR * d)
        t = T(L)
        f = f0 * (1 + 0.03 * np.sin(2 * np.pi * 6 * t))
        ph = 2 * np.pi * np.cumsum(f) / SR
        s = np.sin(ph) + 0.15 * np.sin(2 * ph) + fft_filter(white(L), low=300, high=900) * 0.08
        out.append(s * np.sin(np.pi * np.linspace(0, 1, L)) * 0.3)
        out.append(np.zeros(int(SR * gap), np.float32))
    x = np.concatenate(out + [np.zeros(SR, np.float32)])
    return dsp.reverb(x, 2.5, 0.35, stereo=False)[:, 0]


def crow():
    out = []
    for _ in range(int(dsp.RNG.integers(2, 4))):
        L = int(SR * 0.3)
        t = T(L)
        f = 600 - 150 * t / 0.3
        ph = 2 * np.pi * np.cumsum(f) / SR
        s = np.tanh(4 * np.sin(ph)) + fft_filter(white(L), low=800, high=3500) * 0.6
        out.append(fft_filter(dsp.peak_eq(s, 1400, 8, 2), low=400, high=3500) * adsr(L, 0.02, 0, 1, 0.1) * 0.2)
        out.append(np.zeros(int(SR * 0.3), np.float32))
    x = np.concatenate(out + [np.zeros(SR, np.float32)])
    return dsp.reverb(x, 2.0, 0.35, stereo=False)[:, 0]


def thunder(i):
    L = int(SR * dsp.RNG.uniform(6.0, 9.0))
    t = T(L)
    x = brown(L)
    env = np.zeros(L, np.float32)
    # Několik "valivých" vln.
    for k in range(int(dsp.RNG.integers(3, 7))):
        c = dsp.RNG.uniform(0.2, 0.7) * L / SR
        w = dsp.RNG.uniform(0.4, 1.6)
        env += np.exp(-((t - c) / w) ** 2) * dsp.RNG.uniform(0.4, 1.0)
    env += 0.3 * np.exp(-t / 2.5) * (t > 0.05)
    cut = 120 + 600 * np.clip(env, 0, 1)
    y = dsp.tv_lowpass(x, cut) * env
    y = fft_filter(y, low=25.0)
    return dsp.normalize(dsp.fade(y, 0.4, 1.5), 0.8)


def footstep(surface):
    L = int(SR * 0.22)
    t = T(L)
    if surface == "grass":
        s = fft_filter(white(L), low=900, high=6000) * adsr(L, 0.02, 0.05, 0.4, 0.1) * 0.5
        s += fft_filter(white(L), high=300) * exp_decay(L, 0.02) * 0.4
    elif surface == "gravel":
        s = np.zeros(L, np.float32)
        for _ in range(40):
            k = int(SR * 0.004)
            g = fft_filter(white(k * 4), low=1500, high=7000)[:k] * exp_decay(k, 0.001)
            dsp.place(s, g * dsp.RNG.uniform(0.2, 0.8), int(dsp.RNG.integers(0, int(SR * 0.1))))
        s += fft_filter(white(L), high=400) * exp_decay(L, 0.02) * 0.4
    elif surface == "wood":
        s = np.sin(2 * np.pi * (110 + 40 * np.exp(-t / 0.01)) * t) * exp_decay(L, 0.035)
        s += fft_filter(white(L), low=300, high=2500) * exp_decay(L, 0.01) * 0.4
        s = dsp.peak_eq(s, 220, 6, 2)
    else:  # snow
        s = np.zeros(L, np.float32)
        for _ in range(60):
            k = int(SR * 0.006)
            g = fft_filter(white(k * 4), low=800, high=4000)[:k] * exp_decay(k, 0.002)
            dsp.place(s, g * dsp.RNG.uniform(0.1, 0.5), int(SR * 0.01) + int(dsp.RNG.integers(0, int(SR * 0.15))))
        s += fft_filter(white(L), high=500) * exp_decay(L, 0.03) * 0.3
    return dsp.normalize(s, 0.6)


def click(f=2500.0, length=0.05, level=0.5):
    L = int(SR * length)
    s = fft_filter(white(L), low=f * 0.5, high=f * 2) * exp_decay(L, 0.004)
    s += np.sin(2 * np.pi * f * 0.4 * T(L)) * exp_decay(L, 0.008) * 0.5
    return s * level


def cassette_in():
    out = np.zeros(int(SR * 0.9), np.float32)
    dsp.place(out, click(1800, 0.06, 0.5), 0)
    dsp.place(out, click(1200, 0.08, 0.7), int(SR * 0.18))
    dsp.place(out, click(900, 0.1, 0.9), int(SR * 0.45))
    motor = fft_filter(white(int(SR * 0.3)), low=200, high=900) * 0.05
    dsp.place(out, motor, int(SR * 0.55))
    return out


def cassette_out():
    out = np.zeros(int(SR * 0.7), np.float32)
    dsp.place(out, click(900, 0.1, 0.9), 0)
    dsp.place(out, click(1600, 0.06, 0.5), int(SR * 0.25))
    return out


def needle_drop():
    out = np.zeros(int(SR * 1.5), np.float32)
    dsp.place(out, click(400, 0.08, 0.6), int(SR * 0.05))
    dsp.place(out, dsp.vinyl_crackle(int(SR * 1.4), 20.0, 0.4), int(SR * 0.1))
    return out


def pickup_chime():
    L = int(SR * 1.5)
    t = T(L)
    s = np.zeros(L, np.float32)
    for k, (note, delay) in enumerate(((76, 0.0), (81, 0.09), (88, 0.18))):
        f = float(dsp.midi_hz(note))
        st = int(SR * delay)
        env = np.zeros(L, np.float32)
        env[st:] = exp_decay(L - st, 0.4)
        s += np.sin(2 * np.pi * f * t) * env * 0.25
    return dsp.reverb(s, 1.5, 0.3, stereo=False)[:, 0]


def radio_click():
    return click(3000, 0.04, 0.6)


LOOPS = {
    "wind_soft": (lambda n: wind(n), 30),
    "wind_strong": (lambda n: wind(n, True), 30),
    "leaves": (leaves, 20),
    "stream": (stream, 15),
    "lake": (lake_lap, 20),
    "surf": (surf, 40),
    "rain_light": (lambda n: rain(n), 16),
    "rain_heavy": (lambda n: rain(n, True), 16),
    "rain_roof": (lambda n: rain_roof(n), 16),
    "rain_car": (lambda n: rain_roof(n, True), 16),
    "drips": (drips, 20),
    "crickets": (crickets, 20),
    "grasshoppers": (grasshoppers, 20),
    "frogs": (frogs, 24),
    "radio_static": (radio_static, 6),
    "tape_hiss": (tape_hiss, 6),
    "vinyl": (vinyl_loop, 9),
}

ONESHOTS = {}
for _i in range(6):
    ONESHOTS[f"bird_{_i}"] = (lambda i=_i: bird(i))
for _i in range(2):
    ONESHOTS[f"woodpecker_{_i}"] = woodpecker
    ONESHOTS[f"owl_{_i}"] = owl
    ONESHOTS[f"crow_{_i}"] = crow
    ONESHOTS[f"dog_{_i}"] = dog_bark
for _i in range(3):
    ONESHOTS[f"gull_{_i}"] = gull
for _i in range(4):
    ONESHOTS[f"thunder_{_i}"] = (lambda i=_i: thunder(i))
    for _s in ("grass", "gravel", "wood", "snow"):
        ONESHOTS[f"step_{_s}_{_i}"] = (lambda s=_s: footstep(s))
ONESHOTS.update({
    "church_bell": church_bell, "rooster": rooster, "cassette_in": cassette_in,
    "cassette_out": cassette_out, "needle_drop": needle_drop, "pickup_chime": pickup_chime,
    "radio_click": radio_click,
})


def main():
    only = sys.argv[1:]
    dsp.seed(2026)
    for name, (fn, secs) in LOOPS.items():
        if only and not any(o in name for o in only):
            continue
        n = int((secs + 1.5) * SR)
        x = fn(n)
        x = dsp.make_loop(x, 1.5)
        x = dsp.normalize(x, 0.7) if name not in ("tape_hiss",) else x
        dsp.write_ogg(os.path.join(OUT, name + "_loop.ogg"), x, quality=1, target_sr=22050)
        print(name, "_loop")
    for name, fn in ONESHOTS.items():
        if only and not any(o in name for o in only):
            continue
        x = fn()
        x = dsp.normalize(x, 0.8)
        dsp.write_ogg(os.path.join(OUT, name + ".ogg"), x, quality=2, target_sr=22050)
        print(name)


if __name__ == "__main__":
    main()
