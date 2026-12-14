"""Omega X 0.2.1 — mar calmo da praia (síntese própria, sem gravações de terceiros).

O som antigo era um laço de 2,96 s com "ondas" a cada 1,5 s e grãos de chiado:
soava estourado e repetitivo. Este gera um laço de 20 s:

  * fundo grave e constante do mar ao longe (ruído marrom abaixo de ~380 Hz);
  * quatro ondas em intervalos irregulares (5–6 s), cada uma sobe devagar, quebra
    suave e recua com uma espuma baixinha (sem ataque seco, sem estalos);
  * todo o filtro é feito no domínio da frequência sobre um sinal periódico, então
    o fim emenda com o começo sem nenhum salto.

Uso: python3 tools/rebirth/audio021/ocean_calm.py [saida.wav]
Requer numpy e scipy. Resultado determinístico (semente fixa).
"""
from __future__ import annotations

import sys
import wave
from pathlib import Path

import numpy as np

RATE = 44100
SECONDS = 20.0
SEED = 2021
# (instante do pico em s, força) — espaçamento irregular para não soar mecânico.
WAVES = [(2.6, 1.0), (7.9, 0.78), (13.2, 0.92), (18.1, 0.7)]


def periodic_noise(rng: np.random.Generator, n: int, slope: float, low: float, high: float) -> np.ndarray:
    """Ruído periódico (o laço emenda perfeitamente) com inclinação 1/f^slope e banda suave."""
    spectrum = np.fft.rfft(rng.standard_normal(n))
    freqs = np.fft.rfftfreq(n, 1.0 / RATE)
    f = np.maximum(freqs, 1.0)
    shape = f ** (-slope / 2.0)
    shape *= 1.0 / np.sqrt(1.0 + (low / f) ** 4)      # passa-alta suave (2ª ordem)
    shape *= 1.0 / np.sqrt(1.0 + (f / high) ** 4)     # passa-baixa suave (2ª ordem)
    shape[0] = 0.0
    x = np.fft.irfft(spectrum * shape, n)
    return x / (np.sqrt(np.mean(x * x)) + 1e-12)


def wave_envelope(t: np.ndarray, peak: float, rise: float, fall: float) -> np.ndarray:
    """Envelope circular: sobe em `rise` s (curva suave), desce em `fall` s."""
    d = (t - peak + SECONDS / 2) % SECONDS - SECONDS / 2   # distância circular ao pico
    env = np.where(d < 0, np.exp(-((d / rise) ** 2) * 2.2), np.exp(-d / fall))
    return env


def smooth(x: np.ndarray, seconds: float) -> np.ndarray:
    """Suaviza um envelope de forma circular (sem degraus)."""
    n = len(x)
    k = np.exp(-0.5 * (np.fft.rfftfreq(n, 1.0 / RATE) * seconds * 2.0 * np.pi) ** 2)
    return np.fft.irfft(np.fft.rfft(x) * k, n)


def build() -> np.ndarray:
    n = int(RATE * SECONDS)
    rng = np.random.default_rng(SEED)
    t = np.arange(n) / RATE
    bed = periodic_noise(rng, n, 2.0, 35.0, 380.0)            # fundo grave
    body = periodic_noise(rng, n, 1.3, 120.0, 1100.0)         # corpo da onda
    foam = periodic_noise(rng, n, 1.0, 900.0, 3800.0)         # espuma recuando
    swell = np.zeros(n)
    crest = np.zeros(n)
    recede = np.zeros(n)
    for peak, strength in WAVES:
        swell += strength * wave_envelope(t, peak, 1.9, 2.4)
        crest += strength * wave_envelope(t, peak + 0.25, 1.1, 1.3)
        recede += strength * wave_envelope(t, peak + 1.4, 1.2, 1.9)
    swell, crest, recede = smooth(swell, 0.08), smooth(crest, 0.08), smooth(recede, 0.12)
    # Respiração lenta do fundo junto com as ondas (nunca some, nunca explode).
    out = bed * (0.30 + 0.32 * swell) + body * (0.03 + 0.62 * crest) + foam * (0.01 + 0.17 * recede)
    # Compressão bem leve só para segurar os picos do ruído (sem distorcer).
    out = np.tanh(out * 0.6) / 0.6
    out -= np.mean(out)
    peak_target = 10 ** (-10.0 / 20.0)                          # pico em -10 dBFS
    out *= peak_target / np.max(np.abs(out))
    return out


def write(path: Path, x: np.ndarray) -> None:
    data = np.clip(np.round(x * 32767.0), -32767, 32767).astype("<i2")
    with wave.open(str(path), "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(RATE)
        handle.writeframes(data.tobytes())


if __name__ == "__main__":
    target = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[3] / "audio" / "world_012" / "ocean_waves.wav"
    signal = build()
    write(target, signal)
    rms = 20 * np.log10(np.sqrt(np.mean(signal ** 2)))
    print(f"{target}: {SECONDS:.1f}s, pico -10.0 dBFS, rms {rms:.1f} dBFS")
