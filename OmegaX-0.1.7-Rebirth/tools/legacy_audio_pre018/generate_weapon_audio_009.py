#!/usr/bin/env python3
"""Original Project X weapon Foley, deterministic synthesis, no sampled recordings."""
from pathlib import Path
import math
import random
import struct
import wave

RATE = 22050
ROOT = Path(__file__).resolve().parents[1]
SPECS = {
    "rifle": (0.46, 142.0, 11.0, 0.72, 419),
    "smg": (0.26, 210.0, 19.0, 0.60, 313),
    "shotgun": (1.08, 62.0, 4.5, 0.94, 831),
    "sniper": (0.96, 96.0, 5.8, 0.82, 911),
    "heavy": (0.58, 82.0, 8.0, 0.84, 827),
    "melee": (0.34, 420.0, 13.0, 0.28, 122),
}


def generate(kind, duration, bass, decay, weight, seed):
    rng = random.Random(seed)
    samples = []
    low = 0.0
    previous_noise = 0.0
    phase = 0.0
    for index in range(int(RATE * duration)):
        time = index / RATE
        noise = rng.uniform(-1.0, 1.0)
        low += (noise - low) * (0.07 if kind == "shotgun" else 0.15)
        high = noise - previous_noise * 0.78
        previous_noise = noise
        phase += math.tau * bass * (1.0 + 0.6 * math.exp(-time * 28)) / RATE
        attack = min(1.0, time * 2400)
        crack = high * math.exp(-time * (65 if kind != "sniper" else 100))
        body = (math.sin(phase) * 0.68 + math.sin(phase * 1.49) * 0.17) * math.exp(-time * decay)
        rumble = low * math.exp(-time * decay * 0.80)
        value = attack * (crack * 0.62 + body * weight + rumble * (1.7 if kind == "shotgun" else 0.9))
        if kind == "melee":
            swell = math.sin(min(1, time / duration) * math.pi) ** 2
            value = high * swell * 0.35 + math.sin(phase) * math.exp(-((time - 0.22) / 0.018) ** 2) * 0.18
        if kind == "sniper":
            value += math.sin(math.tau * (950 * time - 480 * time * time)) * math.exp(-time * 12) * 0.12
        samples.append(value)
    # Short outdoor echoes give each weapon a distinct report without a reverb bus.
    echo = samples[:]
    for delay, gain in [(0.047, 0.13), (0.103, 0.07), (0.181, 0.04)]:
        offset = round(RATE * delay)
        for index in range(offset, len(samples)):
            echo[index] += samples[index - offset] * gain
    # Fade only the final 5 ms after echoes so the sample stops at zero,
    # avoiding a click without changing the attack, report or volume.
    tail = min(len(echo), round(RATE * 0.005))
    for index in range(tail):
        phase = index / max(1, tail - 1)
        echo[len(echo) - tail + index] *= 0.5 * (1.0 + math.cos(math.pi * phase))
    peak = max(abs(value) for value in echo)
    pcm = b"".join(struct.pack("<h", round(max(-1, min(1, value / max(peak, 1e-9))) * 30500)) for value in echo)
    path = ROOT / "audio/weapons" / f"{kind}_shot.wav"
    with wave.open(str(path), "wb") as stream:
        stream.setnchannels(1)
        stream.setsampwidth(2)
        stream.setframerate(RATE)
        stream.writeframes(pcm)
    print(path.relative_to(ROOT), len(pcm), "bytes")


if __name__ == "__main__":
    for kind, spec in SPECS.items():
        generate(kind, *spec)
