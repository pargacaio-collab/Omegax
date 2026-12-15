"""Omega X 0.2.1 — mar calmo da praia (síntese própria, sem gravações de terceiros).

O som antigo era um laço de 2,96 s com "ondas" a cada 1,5 s e grãos de chiado:
soava estourado e repetitivo. Este gera um laço de 20 s:

  * marulho distante baixo e claro (0.2.2: sem o ronco grave constante de antes);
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
    # 0.2.2 (hotfix): o fundo antigo era ruído marrom de 35-380 Hz sempre ligado.
    # No celular ele virava um "ronco" constante, parecido com motor/vento, por
    # baixo das ondas — o "som interferindo" que o jogador ouviu. Agora o fundo é
    # um marulho distante bem mais claro e baixo (sem grave abaixo de ~160 Hz) e
    # o som vem quase todo das próprias ondas. Sem compressão tanh (não colore).
    bed = periodic_noise(rng, n, 1.1, 170.0, 1300.0)          # marulho distante
    body = periodic_noise(rng, n, 1.2, 160.0, 1500.0)         # corpo da onda
    foam = periodic_noise(rng, n, 0.7, 1200.0, 5200.0)        # espuma recuando
    swell = np.zeros(n)
    crest = np.zeros(n)
    recede = np.zeros(n)
    for peak, strength in WAVES:
        swell += strength * wave_envelope(t, peak, 1.9, 2.4)
        crest += strength * wave_envelope(t, peak + 0.25, 1.1, 1.3)
        recede += strength * wave_envelope(t, peak + 1.4, 1.2, 1.9)
    swell, crest, recede = smooth(swell, 0.08), smooth(crest, 0.08), smooth(recede, 0.12)
    # espuma "chiando" de verdade: modulação rápida e irregular (bolhinhas estourando)
    fizz = smooth(np.abs(periodic_noise(rng, n, 0.0, 20.0, 160.0)), 0.004)
    fizz = 0.55 + 0.45 * fizz / (np.max(fizz) + 1e-12)
    out = bed * (0.07 + 0.10 * swell) + body * (0.02 + 0.55 * crest) + foam * fizz * (0.01 + 0.24 * recede)
    out -= np.mean(out)
    # Volume pelo RMS (as ondas têm picos altos): -21 dBFS de RMS, como os outros
    # laços de ambiente, e só os picos raros acima de -9 dBFS são arredondados.
    out *= 10 ** (-21.0 / 20.0) / (np.sqrt(np.mean(out * out)) + 1e-12)
    knee, ceiling = 10 ** (-9.0 / 20.0), 10 ** (-6.0 / 20.0)
    over = np.abs(out) > knee
    out[over] = np.sign(out[over]) * (knee + (ceiling - knee) * np.tanh((np.abs(out[over]) - knee) / (ceiling - knee)))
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
    print(f"{target}: {SECONDS:.1f}s, rms {rms:.1f} dBFS")
