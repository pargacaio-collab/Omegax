#!/usr/bin/env python3
"""Create Omega X's original short, quiet fictional-weapon sound.

Offline asset generation only. Uses Python's standard library; no sampled or
downloaded audio is involved.
"""

from __future__ import annotations

import argparse
import math
from pathlib import Path
import random
import struct
import wave


RATE = 22050
DURATION = 0.16
SEED = 382071
PEAK = 20500


def create_samples() -> list[int]:
    rng = random.Random(SEED)
    count = round(RATE * DURATION)
    values = []
    low = 0.0
    body = 0.0
    for index in range(count):
        time = index / RATE
        noise = rng.uniform(-1.0, 1.0)
        low += 0.17 * (noise - low)
        body += 0.035 * (noise - body)
        # Dry broadband snap with a low, non-tonal body. The tail dies quickly.
        snap = (noise - low) * math.exp(-time * 105.0) * 0.30
        punch = low * math.exp(-time * 44.0) * 0.85
        thump = body * math.exp(-time * 30.0) * 1.40
        transient = 0.34 * math.exp(-time * 1800.0) - 0.065 * math.exp(-time * 300.0)
        values.append(snap + punch + thump + transient)
    mean = sum(values) / count
    values = [value - mean for value in values]
    for index in range(count):
        fade_in = min(1.0, index / (RATE * 0.0015))
        fade_out = min(1.0, (count - 1 - index) / (RATE * 0.012))
        values[index] *= max(0.0, fade_in * fade_out)
    peak = max(abs(value) for value in values)
    return [round(value / peak * PEAK) for value in values]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path,
                        default=Path(__file__).resolve().parents[1] / "audio" / "shot.wav")
    args = parser.parse_args()
    samples = create_samples()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(args.output), "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(RATE)
        output.writeframes(struct.pack("<" + "h" * len(samples), *samples))
    print(f"{args.output}: mono PCM16, {RATE} Hz, {len(samples) / RATE:.3f} s; peak {max(abs(x) for x in samples)}")


if __name__ == "__main__":
    main()
