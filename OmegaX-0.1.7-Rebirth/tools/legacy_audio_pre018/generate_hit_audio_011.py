#!/usr/bin/env python3
"""Original quiet hit confirmation; deterministic, no sampled recordings."""
from pathlib import Path
import math
import random
import struct
import wave

ROOT = Path(__file__).resolve().parents[1]
RATE = 22050


def generate():
    destination = ROOT / "audio/combat_011"
    destination.mkdir(parents=True, exist_ok=True)
    for name, frequencies, duration in [
        ("normal", [1120, 1680], 0.075),
        ("shield", [1480, 2220, 2960], 0.12),
        ("elimination", [740, 1110, 1480], 0.22),
    ]:
        rng = random.Random(111 + len(name))
        samples = []
        count = round(RATE * duration)
        for index in range(count):
            t = index / RATE
            attack = min(1.0, t / 0.002)
            tail = min(1.0, (count - 1 - index) / (RATE * 0.006))
            env = attack * tail * math.exp(-t * 24)
            tone = sum(math.sin(math.tau * f * t) / len(frequencies) for f in frequencies)
            samples.append(round((tone * 0.55 + rng.uniform(-1, 1) * 0.12) * env * 20000))
        with wave.open(str(destination / (name + ".wav")), "wb") as stream:
            stream.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
            stream.writeframes(struct.pack("<" + "h" * count, *samples))


if __name__ == "__main__":
    generate()
