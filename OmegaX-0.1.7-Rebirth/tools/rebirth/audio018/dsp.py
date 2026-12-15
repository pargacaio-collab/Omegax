"""Omega X 0.1.8 — núcleo de síntese de efeitos sonoros (original, sem amostras externas).

Tudo é gerado matematicamente: ruídos filtrados, síntese modal (ressonâncias de
material), osciladores com varredura de altura, grãos, reverberação sintética e
um pequeno estágio de masterização. Saída: PCM 16-bit mono 44,1 kHz.
"""
from __future__ import annotations

import math
import struct
import wave

import numpy as np
from scipy import signal

SR = 44100


class Rand:
    """Gerador determinístico por nome de som (o resultado é reproduzível)."""

    def __init__(self, seed: int):
        self.rng = np.random.default_rng(seed)

    def uniform(self, a: float = 0.0, b: float = 1.0, size=None):
        return self.rng.uniform(a, b, size)

    def normal(self, size, scale: float = 1.0):
        return self.rng.normal(0.0, scale, size)


def seconds(n: int) -> float:
    return n / SR


def samples(duration: float) -> int:
    return max(1, int(round(duration * SR)))


def t_axis(duration: float) -> np.ndarray:
    return np.arange(samples(duration)) / SR


# ---------------------------------------------------------------- ruídos

def white(r: Rand, duration: float) -> np.ndarray:
    return r.normal(samples(duration))


def pink(r: Rand, duration: float) -> np.ndarray:
    n = samples(duration)
    spectrum = np.fft.rfft(r.normal(n))
    freqs = np.fft.rfftfreq(n, 1 / SR)
    freqs[0] = freqs[1] if n > 1 else 1.0
    spectrum /= np.sqrt(freqs)
    out = np.fft.irfft(spectrum, n)
    return out / (np.max(np.abs(out)) + 1e-9)


def brown(r: Rand, duration: float) -> np.ndarray:
    out = np.cumsum(r.normal(samples(duration)))
    out = highpass(out, 20)
    return out / (np.max(np.abs(out)) + 1e-9)


# ---------------------------------------------------------------- filtros

def _sos(kind: str, cutoff, order: int = 2):
    nyq = SR / 2
    if isinstance(cutoff, (list, tuple)):
        lo, hi = cutoff
        lo = max(10.0, min(lo, nyq * 0.95))
        hi = max(lo * 1.05, min(hi, nyq * 0.98))
        return signal.butter(order, [lo / nyq, hi / nyq], btype=kind, output="sos")
    cutoff = max(10.0, min(cutoff, nyq * 0.98))
    return signal.butter(order, cutoff / nyq, btype=kind, output="sos")


def lowpass(x, cutoff, order=2):
    return signal.sosfilt(_sos("lowpass", cutoff, order), x)


def highpass(x, cutoff, order=2):
    return signal.sosfilt(_sos("highpass", cutoff, order), x)


def bandpass(x, lo, hi, order=2):
    return signal.sosfilt(_sos("bandpass", (lo, hi), order), x)


def peak(x, freq: float, q: float, gain_db: float):
    """Filtro de pico (EQ paramétrico, RBJ)."""
    a = 10 ** (gain_db / 40)
    w0 = 2 * math.pi * freq / SR
    alpha = math.sin(w0) / (2 * q)
    b = [1 + alpha * a, -2 * math.cos(w0), 1 - alpha * a]
    den = [1 + alpha / a, -2 * math.cos(w0), 1 - alpha / a]
    return signal.lfilter(np.array(b) / den[0], np.array(den) / den[0], x)


def sweep_filter(x, start: float, end: float, kind: str = "lowpass", blocks: int = 48):
    """Filtro com corte variável no tempo (blocos com sobreposição suave)."""
    n = len(x)
    out = np.zeros(n)
    win_len = max(64, n // blocks * 2)
    hop = win_len // 2
    window = np.hanning(win_len)
    norm = np.zeros(n)
    pos = 0
    while pos < n:
        seg = np.zeros(win_len)
        chunk = x[pos:pos + win_len]
        seg[:len(chunk)] = chunk
        frac = min(1.0, pos / max(1, n - 1))
        cutoff = start * (end / start) ** frac
        filtered = signal.sosfiltfilt(_sos(kind, cutoff, 2), seg) if win_len > 15 else seg
        end_idx = min(n, pos + win_len)
        out[pos:end_idx] += (filtered * window)[:end_idx - pos]
        norm[pos:end_idx] += window[:end_idx - pos]
        pos += hop
    return out / np.maximum(norm, 1e-3)


def resonator(x, freq: float, decay: float):
    """Ressonador de 2 polos (corpo oco, tubo, caixa)."""
    r = math.exp(-1.0 / (decay * SR))
    w = 2 * math.pi * freq / SR
    a = [1, -2 * r * math.cos(w), r * r]
    return signal.lfilter([1 - r], a, x)


def comb(x, delay_s: float, feedback: float):
    d = max(1, int(delay_s * SR))
    a = np.zeros(d + 1)
    a[0] = 1
    a[d] = -feedback
    return signal.lfilter([1], a, x)


# ---------------------------------------------------------------- envelopes

def env_exp(duration: float, decay: float, attack: float = 0.002) -> np.ndarray:
    t = t_axis(duration)
    att = np.clip(t / max(attack, 1e-5), 0, 1)
    return att * np.exp(-t / max(decay, 1e-5))


def env_adsr(duration: float, a: float, d: float, s: float, r: float) -> np.ndarray:
    t = t_axis(duration)
    out = np.ones_like(t) * s
    out[t < a] = t[t < a] / max(a, 1e-5)
    dm = (t >= a) & (t < a + d)
    out[dm] = 1 - (1 - s) * (t[dm] - a) / max(d, 1e-5)
    rel_start = duration - r
    rm = t >= rel_start
    out[rm] *= np.clip(1 - (t[rm] - rel_start) / max(r, 1e-5), 0, 1)
    return out


def env_points(duration: float, points) -> np.ndarray:
    """Envelope linear por pontos (tempo, valor)."""
    t = t_axis(duration)
    ts = [p[0] for p in points]
    vs = [p[1] for p in points]
    return np.interp(t, ts, vs)


def fade(x, fade_in: float = 0.002, fade_out: float = 0.01):
    x = x.copy()
    n_in = min(len(x), samples(fade_in))
    n_out = min(len(x), samples(fade_out))
    if n_in > 0:
        x[:n_in] *= np.sin(np.linspace(0, math.pi / 2, n_in)) ** 2
    if n_out > 0:
        x[-n_out:] *= np.cos(np.linspace(0, math.pi / 2, n_out)) ** 2
    return x


# ---------------------------------------------------------------- osciladores

def osc(freq_curve, duration: float, shape: str = "sine", phase: float = 0.0):
    n = samples(duration)
    if np.isscalar(freq_curve):
        freq = np.full(n, float(freq_curve))
    else:
        freq = np.asarray(freq_curve, dtype=float)[:n]
        if len(freq) < n:
            freq = np.pad(freq, (0, n - len(freq)), mode="edge")
    ph = phase + 2 * math.pi * np.cumsum(freq) / SR
    if shape == "sine":
        return np.sin(ph)
    if shape == "tri":
        return 2 / math.pi * np.arcsin(np.sin(ph))
    if shape == "saw":
        return 2 * ((ph / (2 * math.pi)) % 1.0) - 1
    if shape == "square":
        return np.sign(np.sin(ph))
    raise ValueError(shape)


def glide(start: float, end: float, duration: float, curve: float = 1.0):
    """Curva exponencial de frequência (start -> end)."""
    t = np.linspace(0, 1, samples(duration)) ** curve
    return start * (end / start) ** t


def fm(carrier, ratio: float, index, duration: float):
    mod = osc(np.asarray(carrier) * ratio if not np.isscalar(carrier) else carrier * ratio, duration)
    idx = index if np.isscalar(index) else np.asarray(index)[:samples(duration)]
    n = samples(duration)
    car = np.full(n, carrier) if np.isscalar(carrier) else np.asarray(carrier)[:n]
    ph = 2 * math.pi * np.cumsum(car) / SR + idx * mod
    return np.sin(ph)


# ---------------------------------------------------------------- síntese modal

def modal(r: Rand, duration: float, modes, strike: float = 0.0015, jitter: float = 0.0):
    """Soma de senoides amortecidas: (freq, decay_s, amp). Base de madeira, metal, pedra."""
    t = t_axis(duration)
    out = np.zeros_like(t)
    for freq, decay, amp in modes:
        f = freq * (1 + r.uniform(-jitter, jitter)) if jitter else freq
        if f >= SR / 2 * 0.95:
            continue
        out += amp * np.sin(2 * math.pi * f * t + r.uniform(0, 2 * math.pi)) * np.exp(-t / decay)
    # golpe: transiente curto de ruído que "excita" os modos
    hit = white(r, duration) * np.exp(-t / strike)
    return out + 0.25 * hit


def material_modes(material: str, base: float, count: int = 6):
    """Proporções de modos inspiradas em placas/barras reais (não harmônicas)."""
    table = {
        "wood": ([1.0, 2.31, 3.89, 5.12, 6.7, 8.4], 0.035, 0.6),
        "metal": ([1.0, 2.76, 5.40, 8.93, 13.34, 18.64], 0.35, 0.7),
        "stone": ([1.0, 1.73, 2.91, 4.12, 5.63, 7.0], 0.018, 0.55),
        "glass": ([1.0, 2.32, 4.25, 6.63, 9.38, 12.1], 0.45, 0.75),
        "plastic": ([1.0, 1.98, 3.2, 4.4, 5.9, 7.3], 0.02, 0.5),
    }
    ratios, decay, falloff = table[material]
    return [(base * ratios[i], decay * (0.85 ** i), falloff ** i) for i in range(min(count, len(ratios)))]


# ---------------------------------------------------------------- texturas granulares

def grains(r: Rand, duration: float, density: float, grain_len=(0.002, 0.012), band=(800, 6000),
           amp_curve=None, decay_curve: float = 1.0) -> np.ndarray:
    """Nuvem de microimpactos (cascalho, grama, fogo crepitando, tecido)."""
    n = samples(duration)
    out = np.zeros(n)
    count = int(density * duration)
    for _ in range(count):
        start = int(r.uniform(0, 1) ** decay_curve * n)
        length = samples(r.uniform(*grain_len))
        if start + length >= n:
            continue
        g = r.normal(length) * np.hanning(length)
        lo = r.uniform(band[0], band[0] * 1.6)
        hi = min(band[1], lo * r.uniform(1.8, 4.0))
        if length > 24:
            g = bandpass(g, lo, hi, 2)
        gain = r.uniform(0.3, 1.0)
        if amp_curve is not None:
            gain *= amp_curve[start]
        out[start:start + length] += g * gain
    return out


# ---------------------------------------------------------------- espaço

def reverb(x, room: float = 0.6, decay: float = 0.35, wet: float = 0.18, seed: int = 7, predelay: float = 0.008,
           brightness: float = 5000):
    """Reverberação por convolução com resposta sintética (sem amostras externas)."""
    r = Rand(seed)
    length = decay * 3
    ir = r.normal(samples(length)) * np.exp(-t_axis(length) / decay)
    ir = lowpass(ir, brightness)
    early = np.zeros(samples(0.06))
    for _ in range(6):
        early[int(r.uniform(0.003, 0.055) * SR)] += r.uniform(0.3, 0.8) * room
    ir[:len(early)] += early
    ir = np.concatenate([np.zeros(samples(predelay)), ir])
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    tail = signal.fftconvolve(x, ir)[:len(x)]
    return x * (1 - wet) + tail * wet * 1.4


def slap(x, delay: float, gain: float, cutoff: float = 2500):
    """Eco curto de céu aberto (reflexo do terreno/árvores)."""
    d = samples(delay)
    out = x.copy()
    if d < len(x):
        out[d:] += lowpass(x[:-d], cutoff) * gain
    return out


# ---------------------------------------------------------------- cor e dinâmica

def saturate(x, drive: float = 2.0):
    return np.tanh(x * drive) / math.tanh(drive)


def place(base: np.ndarray, layer: np.ndarray, at: float, gain: float = 1.0) -> np.ndarray:
    start = samples(at) if at > 0 else 0
    if start >= len(base):
        return base
    end = min(len(base), start + len(layer))
    base[start:end] += layer[:end - start] * gain
    return base


def fit(x: np.ndarray, duration: float) -> np.ndarray:
    n = samples(duration)
    if len(x) >= n:
        return x[:n]
    return np.pad(x, (0, n - len(x)))


def normalize(x, peak_db: float = -1.0):
    x = x - np.mean(x)
    p = np.max(np.abs(x)) + 1e-12
    return x * (10 ** (peak_db / 20) / p)


def loudness(x, rms_db: float, ceiling_db: float = -1.0):
    """Ajusta o volume percebido (RMS das partes audíveis) com teto de pico suave."""
    x = x - np.mean(x)
    frame = max(1, samples(0.02))
    frames = len(x) // frame
    if frames:
        blocks = x[:frames * frame].reshape(frames, frame)
        energies = np.sqrt(np.mean(blocks ** 2, axis=1))
        threshold = np.max(energies) * 0.1
        active = energies[energies >= threshold]
        current = 20 * math.log10(np.sqrt(np.mean(active ** 2)) + 1e-12)
    else:
        current = 20 * math.log10(np.sqrt(np.mean(x ** 2)) + 1e-12)
    x = x * 10 ** ((rms_db - current) / 20)
    ceiling = 10 ** (ceiling_db / 20)
    over = np.abs(x) > ceiling * 0.7
    if np.any(over):
        # compressão suave apenas nos picos (limitador tanh acima de 70% do teto)
        knee = ceiling * 0.7
        excess = np.abs(x[over]) - knee
        x[over] = np.sign(x[over]) * (knee + (ceiling - knee) * np.tanh(excess / (ceiling - knee)))
    return x


def loop_seamless(x: np.ndarray, crossfade: float = 0.25) -> np.ndarray:
    """Dobra o fim sobre o início com potência constante: o loop não estala."""
    n = len(x)
    c = min(samples(crossfade), n // 3)
    body = x[:n - c].copy()
    tail = x[n - c:]
    ramp = np.linspace(0, math.pi / 2, c)
    body[:c] = body[:c] * np.sin(ramp) + tail * np.cos(ramp)
    return body


def write_wav(path: str, x: np.ndarray):
    x = np.clip(x, -1.0, 1.0)
    data = (x * 32767).astype("<i2").tobytes()
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)


def stats(x: np.ndarray) -> dict:
    p = float(np.max(np.abs(x))) + 1e-12
    rms = float(np.sqrt(np.mean(x ** 2))) + 1e-12
    return {"peak_dbfs": round(20 * math.log10(p), 3), "rms_dbfs": round(20 * math.log10(rms), 3),
            "dc_offset": round(float(np.mean(x)), 8)}
