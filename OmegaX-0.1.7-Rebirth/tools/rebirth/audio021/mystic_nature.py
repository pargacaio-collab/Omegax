"""Omega X 0.2.1 — sons de ambiente da natureza (síntese própria, sem gravações de terceiros).

Gera três laços longos, todos periódicos (o fim emenda com o começo sem salto):

  * audio/world_021/heal_tree_hum.wav (16 s) — a árvore de cura: acorde quente e
    calmo (lá maior) que respira devagar, com sininhos de cristal espaçados;
  * audio/world_021/corrupted_forest_night.wav (20 s) — Floresta Corrompida: zumbido
    grave e místico, sopro sussurrado, dois grilos e brilhinhos de vaga-lume;
  * audio/world_021/forest_day.wav (20 s) — florestas normais: folhas ao vento e
    alguns passarinhos distantes.

Tudo é feito no domínio da frequência ou com eventos posicionados de forma circular,
então não existe emenda. Resultado determinístico (sementes fixas).

Uso: python3 tools/rebirth/audio021/mystic_nature.py [pasta_audio]
Requer numpy.
"""
from __future__ import annotations

import sys
import wave
from pathlib import Path

import numpy as np

RATE = 44100
TARGET_RMS_DB = -21.0      # mesmo nível dos outros laços de ambiente do jogo
PEAK_CEILING_DB = -4.0

FILES = {
    "audio/world_021/heal_tree_hum.wav": ("heal", 16.0, 2101),
    "audio/world_021/corrupted_forest_night.wav": ("night", 20.0, 2102),
    "audio/world_021/forest_day.wav": ("day", 20.0, 2103),
}


def snap(freq: float, seconds: float) -> float:
    """Arredonda a frequência para um número inteiro de ciclos no laço (emenda perfeita)."""
    return round(freq * seconds) / seconds


def periodic_noise(rng: np.random.Generator, n: int, slope: float, low: float, high: float) -> np.ndarray:
    spectrum = np.fft.rfft(rng.standard_normal(n))
    f = np.maximum(np.fft.rfftfreq(n, 1.0 / RATE), 1.0)
    shape = f ** (-slope / 2.0)
    shape *= 1.0 / np.sqrt(1.0 + (low / f) ** 4)
    shape *= 1.0 / np.sqrt(1.0 + (f / high) ** 4)
    shape[0] = 0.0
    x = np.fft.irfft(spectrum * shape, n)
    return x / (np.sqrt(np.mean(x * x)) + 1e-12)


def slow_envelope(rng: np.random.Generator, n: int, seconds: float, cycles: int, low: float, high: float) -> np.ndarray:
    """Envelope lento e irregular, periódico (soma de poucas senoides com ciclos inteiros)."""
    t = np.arange(n) / RATE
    env = np.zeros(n)
    for k in range(1, cycles + 1):
        env += rng.uniform(0.3, 1.0) / k * np.sin(2 * np.pi * k * t / seconds + rng.uniform(0, 2 * np.pi))
    env = (env - env.min()) / (env.max() - env.min() + 1e-12)
    return low + (high - low) * env


def place(out: np.ndarray, event: np.ndarray, start: int) -> None:
    """Soma um evento de forma circular (o que passar do fim volta para o começo)."""
    n = len(out)
    idx = (start + np.arange(len(event))) % n
    np.add.at(out, idx, event)


def bell(freq: float, seconds: float, decay: float, partials=((1.0, 1.0), (2.76, 0.32), (5.40, 0.11))) -> np.ndarray:
    t = np.arange(int(RATE * seconds)) / RATE
    x = np.zeros_like(t)
    for ratio, gain in partials:
        x += gain * np.sin(2 * np.pi * freq * ratio * t) * np.exp(-t * ratio / decay)
    attack = np.minimum(1.0, t / 0.012)
    return x * (0.5 - 0.5 * np.cos(np.pi * attack))


def heal(seconds: float, seed: int) -> np.ndarray:
    n = int(RATE * seconds)
    rng = np.random.default_rng(seed)
    t = np.arange(n) / RATE
    out = np.zeros(n)
    # Acorde de lá maior com nona, bem aberto e suave; cada nota tem duas vozes
    # levemente desafinadas (coro) e respira em ciclos lentos diferentes.
    for base, gain in [(110.0, 0.55), (220.0, 0.9), (277.18, 0.55), (329.63, 0.7), (440.0, 0.45), (493.88, 0.25), (554.37, 0.3)]:
        breath = slow_envelope(rng, n, seconds, 3, 0.55, 1.0)
        for detune in (-0.25, 0.25):
            f = snap(base + detune, seconds)
            out += gain * breath * (np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) + 0.12 * np.sin(2 * np.pi * 2 * f * t))
    # Ar brilhante bem baixinho (sopro de luz).
    air = periodic_noise(rng, n, 1.0, 2500.0, 7000.0) * slow_envelope(rng, n, seconds, 4, 0.2, 1.0)
    out += 0.10 * air
    # Sininhos de cristal (pentatônica de lá, agudos), espaçados de forma irregular.
    notes = [1760.0, 1975.53, 2217.46, 2637.02, 2959.96, 3520.0]
    when = 0.35
    while when < seconds:
        f = notes[rng.integers(len(notes))]
        place(out, 0.9 * rng.uniform(0.5, 1.0) * bell(f, 2.2, 0.9), int(when * RATE))
        when += rng.uniform(0.7, 1.6)
    return out


def night(seconds: float, seed: int) -> np.ndarray:
    n = int(RATE * seconds)
    rng = np.random.default_rng(seed)
    t = np.arange(n) / RATE
    out = np.zeros(n)
    # Zumbido grave e místico com batimento lento.
    for base, gain in [(55.0, 0.9), (82.5, 0.55), (110.4, 0.35), (164.8, 0.18)]:
        f = snap(base, seconds)
        out += gain * slow_envelope(rng, n, seconds, 2, 0.6, 1.0) * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28))
    # Sopro sussurrado entre as árvores.
    out += 0.42 * periodic_noise(rng, n, 1.4, 250.0, 1400.0) * slow_envelope(rng, n, seconds, 4, 0.25, 1.0)
    # Dois grilos (pulsos curtinhos agrupados), ritmos diferentes, um mais longe.
    for carrier, period, gain in [(4300.0, 0.625, 0.55), (3850.0, 20.0 / 27.0, 0.32)]:
        pulse_t = np.arange(int(RATE * 0.016)) / RATE
        pulse = np.sin(np.pi * pulse_t / pulse_t[-1]) ** 2 * np.sin(2 * np.pi * carrier * pulse_t)
        chirp = np.zeros(int(RATE * 0.16))
        for k in range(3):
            start = int(RATE * 0.042 * k)
            chirp[start:start + len(pulse)] += pulse
        count = int(round(seconds / period))
        offset = rng.uniform(0, period)
        for k in range(count):
            place(out, gain * rng.uniform(0.7, 1.0) * chirp, int((offset + k * seconds / count) * RATE))
    # Vaga-lumes: brilhinhos de vidro bem agudos e espaçados.
    when = 0.2
    while when < seconds:
        f = rng.uniform(5200.0, 7400.0)
        place(out, 0.22 * bell(f, 0.35, 0.09, ((1.0, 1.0), (1.5, 0.2))), int(when * RATE))
        when += rng.uniform(0.25, 1.1)
    # Notas místicas graves de cristal, muito raras.
    for when, f in [(3.1, 659.26), (11.4, 493.88), (16.8, 587.33)]:
        place(out, 0.35 * bell(f, 4.0, 1.6), int(when * RATE))
    return out


def bird_phrase(rng: np.random.Generator) -> np.ndarray:
    notes = []
    base = rng.uniform(2600.0, 4200.0)
    for _ in range(rng.integers(2, 6)):
        dur = rng.uniform(0.06, 0.14)
        tt = np.arange(int(RATE * dur)) / RATE
        sweep = base * (1.0 + rng.uniform(-0.25, 0.25) * tt / dur)
        phase = 2 * np.pi * np.cumsum(sweep) / RATE
        tone = np.sin(phase + 0.6 * np.sin(2 * np.pi * 38.0 * tt)) * np.sin(np.pi * tt / tt[-1]) ** 2
        notes.append(tone)
        notes.append(np.zeros(int(RATE * rng.uniform(0.03, 0.09))))
        base *= rng.uniform(0.88, 1.12)
    return np.concatenate(notes)


def day(seconds: float, seed: int) -> np.ndarray:
    n = int(RATE * seconds)
    rng = np.random.default_rng(seed)
    out = np.zeros(n)
    # Folhas mexendo com rajadas suaves e um fundo de vento bem baixo.
    gust = slow_envelope(rng, n, seconds, 6, 0.15, 1.0)
    out += 0.85 * periodic_noise(rng, n, 1.0, 600.0, 4200.0) * gust
    out += 0.45 * periodic_noise(rng, n, 1.8, 60.0, 420.0) * (0.6 + 0.4 * gust)
    # Passarinhos distantes, frases curtas em momentos irregulares.
    when = 0.8
    while when < seconds:
        place(out, rng.uniform(0.35, 0.85) * bird_phrase(rng), int(when * RATE))
        when += rng.uniform(1.8, 4.2)
    return out


def finish(x: np.ndarray) -> np.ndarray:
    x = x - np.mean(x)
    x *= 10 ** (TARGET_RMS_DB / 20.0) / (np.sqrt(np.mean(x * x)) + 1e-12)
    ceiling = 10 ** (PEAK_CEILING_DB / 20.0)
    x = np.tanh(x / ceiling) * ceiling          # segura só os picos (sininhos/grilos)
    x -= np.mean(x)
    return x


BUILDERS = {"heal": heal, "night": night, "day": day}


def build(path: str) -> np.ndarray:
    kind, seconds, seed = FILES[path]
    return finish(BUILDERS[kind](seconds, seed))


def write(path: Path, x: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    data = np.clip(np.round(x * 32767.0), -32767, 32767).astype("<i2")
    with wave.open(str(path), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(RATE)
        handle.writeframes(data.tobytes())


if __name__ == "__main__":
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[3]
    for relative in FILES:
        signal = build(relative)
        write(root / relative, signal)
        rms = 20 * np.log10(np.sqrt(np.mean(signal ** 2)))
        peak = 20 * np.log10(np.max(np.abs(signal)))
        print(f"{relative}: {len(signal) / RATE:.1f}s rms {rms:.1f} dBFS pico {peak:.1f} dBFS")
