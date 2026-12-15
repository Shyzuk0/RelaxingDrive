"""Sdílené DSP funkce pro generování hudby a zvuků (jen numpy).

Všechno pracuje s float32 poli, vzorkovací frekvence SR.
"""
import os
import subprocess
import wave

import numpy as np

SR = 32000
RNG = np.random.default_rng(7)


def seed(s):
    global RNG
    RNG = np.random.default_rng(s)
    return RNG


def t_axis(dur, sr=SR):
    return np.arange(int(dur * sr), dtype=np.float32) / sr


def midi_hz(n):
    return 440.0 * 2.0 ** ((np.asarray(n, dtype=np.float64) - 69) / 12.0)


def adsr(n, a, d, s, r, sr=SR):
    """Obálka délky n vzorků (a, d, r v sekundách, s = úroveň)."""
    env = np.full(n, s, dtype=np.float32)
    ia, idd, ir = int(a * sr), int(d * sr), int(r * sr)
    ia = min(ia, n)
    if ia > 0:
        env[:ia] = np.linspace(0, 1, ia, dtype=np.float32)
    end_d = min(ia + idd, n)
    if end_d > ia:
        env[ia:end_d] = np.linspace(1, s, end_d - ia, dtype=np.float32)
    if ir > 0:
        ir = min(ir, n)
        env[n - ir:] *= np.linspace(1, 0, ir, dtype=np.float32)
    return env


def exp_decay(n, tau, sr=SR):
    return np.exp(-np.arange(n, dtype=np.float32) / (tau * sr)).astype(np.float32)


# --- Filtry přes FFT -------------------------------------------------------------

def _gain_curve(freqs, low=None, high=None, order=2):
    g = np.ones_like(freqs)
    if high is not None:
        g *= 1.0 / np.sqrt(1.0 + (freqs / high) ** (2 * order))
    if low is not None:
        f = np.maximum(freqs, 1e-3)
        g *= 1.0 / np.sqrt(1.0 + (low / f) ** (2 * order))
    return g


def fft_filter(x, low=None, high=None, order=2, sr=SR):
    """Statický filtr (dolní/horní propust) na celý signál. x: (n,) nebo (n, 2)."""
    n = x.shape[0]
    nfft = 1 << int(np.ceil(np.log2(n + 1)))
    X = np.fft.rfft(x, nfft, axis=0)
    freqs = np.fft.rfftfreq(nfft, 1.0 / sr)
    g = _gain_curve(freqs, low, high, order)
    if x.ndim == 2:
        g = g[:, None]
    return np.fft.irfft(X * g, nfft, axis=0)[:n].astype(np.float32)


def peak_eq(x, f0, gain_db, q=1.0, sr=SR):
    n = x.shape[0]
    nfft = 1 << int(np.ceil(np.log2(n + 1)))
    X = np.fft.rfft(x, nfft, axis=0)
    freqs = np.fft.rfftfreq(nfft, 1.0 / sr)
    bw = f0 / q
    g = 1.0 + (10 ** (gain_db / 20.0) - 1.0) * np.exp(-0.5 * ((freqs - f0) / (bw * 0.5)) ** 2)
    if x.ndim == 2:
        g = g[:, None]
    return np.fft.irfft(X * g, nfft, axis=0)[:n].astype(np.float32)


def tv_lowpass(x, cutoff, frame=2048, sr=SR):
    """Časově proměnná dolní propust (STFT). cutoff: pole Hz délky len(x)."""
    hop = frame // 4
    n = len(x)
    pad = np.concatenate([np.zeros(frame, np.float32), x, np.zeros(frame, np.float32)])
    win = np.hanning(frame).astype(np.float32)
    freqs = np.fft.rfftfreq(frame, 1.0 / sr)
    out = np.zeros_like(pad)
    norm = np.zeros_like(pad)
    nframes = (len(pad) - frame) // hop
    idx = np.arange(frame)[None, :] + hop * np.arange(nframes)[:, None]
    frames = pad[idx] * win
    centers = np.clip(hop * np.arange(nframes) + frame // 2 - frame, 0, n - 1)
    fc = cutoff[centers][:, None]
    g = 1.0 / np.sqrt(1.0 + (freqs[None, :] / fc) ** 4)
    spec = np.fft.rfft(frames, axis=1) * g
    rec = np.fft.irfft(spec, frame, axis=1).astype(np.float32) * win
    np.add.at(out, idx, rec)
    np.add.at(norm, idx, np.broadcast_to(win * win, rec.shape))
    out = out / np.maximum(norm, 1e-3)
    return out[frame:frame + n]


def onepole_lp_coef(fc, sr=SR):
    return 1.0 - np.exp(-2 * np.pi * fc / sr)


# --- Šumy ------------------------------------------------------------------------

def white(n):
    return RNG.standard_normal(n).astype(np.float32)


def pink(n):
    x = white(n)
    return fft_filter_slope(x, -3.0)


def brown(n):
    return fft_filter_slope(white(n), -6.0)


def fft_filter_slope(x, db_per_oct, sr=SR):
    n = len(x)
    nfft = 1 << int(np.ceil(np.log2(n + 1)))
    X = np.fft.rfft(x, nfft)
    f = np.fft.rfftfreq(nfft, 1.0 / sr)
    f[0] = f[1]
    g = (f / 1000.0) ** (db_per_oct / 6.02)
    y = np.fft.irfft(X * g, nfft)[:n]
    return (y / (np.std(y) + 1e-9)).astype(np.float32)


# --- Prostor a efekty --------------------------------------------------------------

def reverb(x, seconds=2.0, wet=0.25, predelay=0.02, damp=6000.0, sr=SR, stereo=True):
    """Konvoluční dozvuk se syntetickou odezvou (šum s exponenciálním útlumem)."""
    n_ir = int(seconds * sr)
    t = np.arange(n_ir, dtype=np.float32) / sr
    env = np.exp(-6.9 * t / seconds).astype(np.float32)
    pre = int(predelay * sr)
    irs = []
    for _ in range(2 if stereo else 1):
        ir = white(n_ir) * env
        ir = fft_filter(ir, low=150.0, high=damp)
        ir = np.concatenate([np.zeros(pre, np.float32), ir])
        ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
        irs.append(ir)
    mono = x if x.ndim == 1 else x.mean(axis=1)
    n = len(mono)
    nfft = 1 << int(np.ceil(np.log2(n + len(irs[0]))))
    M = np.fft.rfft(mono, nfft)
    outs = [np.fft.irfft(M * np.fft.rfft(ir, nfft), nfft)[:n].astype(np.float32) for ir in irs]
    dry = x if x.ndim == 2 else np.stack([x, x], axis=1)
    wet_sig = np.stack([outs[0], outs[-1]], axis=1)
    return (dry * (1.0 - wet * 0.5) + wet_sig * wet).astype(np.float32)


def soft_clip(x, drive=1.0):
    return (np.tanh(x * drive) / np.tanh(drive)).astype(np.float32)


def wow_flutter(x, depth=0.0015, rate=0.6, flutter=0.0004, sr=SR):
    """Kolísání rychlosti pásku/desky – posun čtecí hlavy."""
    n = x.shape[0]
    t = np.arange(n) / sr
    phase = RNG.uniform(0, 6.28)
    # Integrál kolísání rychlosti = posun v čase (vzorky).
    off = (depth / (2 * np.pi * rate)) * np.sin(2 * np.pi * rate * t + phase) \
        + (flutter / (2 * np.pi * 7.3)) * np.sin(2 * np.pi * 7.3 * t)
    pos = np.arange(n) + off * sr
    pos = np.clip(pos, 0, n - 1)
    if x.ndim == 1:
        return np.interp(pos, np.arange(n), x).astype(np.float32)
    return np.stack([np.interp(pos, np.arange(n), x[:, c]) for c in range(x.shape[1])], axis=1).astype(np.float32)


def vinyl_crackle(n, density=6.0, level=0.05):
    out = np.zeros(n, np.float32)
    count = int(n / SR * density)
    pos = RNG.integers(0, n, count)
    amp = RNG.exponential(1.0, count).astype(np.float32) * level
    out[pos] = amp * RNG.choice([-1.0, 1.0], count)
    out = fft_filter(out, low=800.0, high=9000.0)
    hiss = pink(n) * level * 0.08
    return out + fft_filter(hiss, low=300.0, high=7000.0)


def pan(x, p):
    """p: -1 vlevo .. 1 vpravo (constant power)."""
    a = (p + 1.0) * np.pi / 4.0
    return np.stack([x * np.cos(a), x * np.sin(a)], axis=1).astype(np.float32)


def place(buf, sig, start):
    """Přičte sig do buf od indexu start (ořízne na konci)."""
    if start >= len(buf):
        return
    end = min(len(buf), start + len(sig))
    buf[start:end] += sig[: end - start]


def normalize(x, peak=0.89):
    m = np.max(np.abs(x)) + 1e-9
    return (x * (peak / m)).astype(np.float32)


def fade(x, fin=0.0, fout=0.0, sr=SR):
    x = x.copy()
    n = x.shape[0]
    a, b = int(fin * sr), int(fout * sr)
    if a:
        g = np.linspace(0, 1, a, dtype=np.float32)
        x[:a] *= g if x.ndim == 1 else g[:, None]
    if b:
        g = np.linspace(1, 0, b, dtype=np.float32)
        x[n - b:] *= g if x.ndim == 1 else g[:, None]
    return x


def make_loop(x, xfade=1.0, sr=SR):
    """Ze signálu udělá plynulou smyčku: konec se prolne do začátku."""
    k = int(xfade * sr)
    body = x[:-k].copy()
    tail = x[-k:]
    g = np.linspace(0, 1, k, dtype=np.float32)
    if x.ndim == 2:
        g = g[:, None]
    body[:k] = body[:k] * g + tail * (1.0 - g)
    return body


# --- Uložení ---------------------------------------------------------------------

def write_ogg(path, x, sr=SR, quality=2, target_sr=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    x = np.clip(x, -1.0, 1.0)
    ch = 1 if x.ndim == 1 else x.shape[1]
    tmp = path + ".tmp.wav"
    with wave.open(tmp, "wb") as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    cmd = ["oggenc", "-Q", "-q", str(quality), "-o", path]
    if target_sr and target_sr != sr:
        cmd[1:1] = ["--resample", str(target_sr)]
    cmd.append(tmp)
    subprocess.run(cmd, check=True)
    os.remove(tmp)
