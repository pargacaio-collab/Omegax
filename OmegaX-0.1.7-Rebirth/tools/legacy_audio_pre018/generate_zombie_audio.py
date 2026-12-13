#!/usr/bin/env python3
"""Create Omega X's original zombie voices, without recordings or sample libraries.

Offline only; Python's standard library is sufficient. Six short mono PCM16 files
use a jittered glottal source, vocal-formant resonators, subharmonics and breath.
Run: python3 tools/generate_zombie_audio.py [--output audio/zombies]
"""

from __future__ import annotations

import argparse
import math
from pathlib import Path
import random
import struct
import wave

RATE = 22_050


def resonator(source: list[float], frequency: float, width: float) -> list[float]:
    radius = math.exp(-math.pi * width / RATE)
    feedback = 2.0 * radius * math.cos(math.tau * frequency / RATE)
    previous = older = 0.0
    result = []
    for sample in source:
        value = (1.0 - radius) * sample + feedback * previous - radius * radius * older
        older, previous = previous, value
        result.append(value)
    return result


def voice(kind: str, seed: int, duration: float) -> list[float]:
    rng = random.Random(seed)
    phase = 0.0
    breath = 0.0
    source = []
    air = []
    for index in range(round(RATE * duration)):
        t = index / RATE
        x = t / duration
        if kind == "idle":
            pitch = 70.0 + 12.0 * math.sin(math.pi * x) + 3.0 * math.sin(t * 19.0)
        elif kind == "hurt":
            pitch = 132.0 - 48.0 * x + 7.0 * math.sin(t * 43.0)
        else:
            pitch = 99.0 - 55.0 * x + 4.0 * math.sin(t * 21.0)
        pitch *= 0.94 + (seed % 7) * 0.022
        phase += math.tau * pitch * (1.0 + rng.uniform(-0.025, 0.025)) / RATE
        white = rng.uniform(-1.0, 1.0)
        breath += 0.19 * (white - breath)
        # Uneven vocal folds: a rough, voiced growl rather than a pure oscillator.
        glottal = sum(math.sin(phase * harmonic) / harmonic for harmonic in range(1, 12))
        rasp = 0.72 + 0.20 * math.sin(phase * 0.5) + 0.08 * math.sin(t * 137.0)
        source.append(math.tanh(glottal * 1.8) * rasp + breath * (0.45 if kind == "hurt" else 0.24))
        air.append(breath)
    formants = (420.0, 1150.0, 2050.0) if kind == "hurt" else (310.0, 780.0, 1480.0)
    layers = [resonator(source, frequency * (0.95 + seed % 3 * 0.045), width)
              for frequency, width in zip(formants, (90.0, 140.0, 210.0))]
    result = []
    for index, sample in enumerate(source):
        t = index / RATE
        x = t / duration
        if kind == "idle":
            envelope = math.sin(math.pi * x) ** 1.3 * (0.82 + 0.18 * math.sin(t * 8.0))
        elif kind == "hurt":
            envelope = min(1.0, t / 0.018) * (1.0 - x) ** 1.2
        else:
            envelope = min(1.0, t / 0.035) * (1.0 - x) ** 0.9
        voiced = layers[0][index] * 0.80 + layers[1][index] * 0.44 + layers[2][index] * 0.18
        exhale = air[index] * (0.08 + 0.50 * x if kind == "death" else 0.06)
        edge = min(1.0, t / 0.006, (duration - t) / 0.018)
        result.append((voiced + sample * 0.035 + exhale) * envelope * max(0.0, edge))
    mean = sum(result) / len(result)
    result = [sample - mean for sample in result]
    peak = max(abs(sample) for sample in result)
    return [sample * 0.72 / max(peak, 1e-8) for sample in result]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=Path(__file__).resolve().parents[1] / "audio" / "zombies")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    for kind, durations in {"idle": (1.25, 1.55), "hurt": (0.43, 0.55), "death": (1.20, 1.45)}.items():
        for variant, duration in enumerate(durations, 1):
            samples = voice(kind, 3127 + variant * 51 + len(kind) * 17, duration)
            path = args.output / f"{kind}_{variant}.wav"
            with wave.open(str(path), "wb") as output:
                output.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
                output.writeframes(b"".join(struct.pack("<h", round(sample * 32767)) for sample in samples))
            print(f"{path.name}: {duration:.2f}s, mono PCM16/{RATE}Hz")


if __name__ == "__main__":
    main()
